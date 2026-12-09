/// Reglas para saber si el usuario nombró un producto concreto o solo su
/// tipo. "le vendí tres pantalones" no dice cuál pantalón; "tres pantalones
/// Levi" sí. El modelo tiende a adivinar (o a agregar todos los parecidos),
/// así que el borrador lo comprueba contra lo que el usuario escribió.
class ProductMention {
  ProductMention._();

  static const _stopWords = {
    'de',
    'del',
    'la',
    'las',
    'el',
    'los',
    'un',
    'una',
    'unos',
    'unas',
    'para',
    'por',
    'con',
    'y',
    'en',
    'a',
    'al',
  };

  static String normalize(String value) => value
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ü', 'u')
      .replaceAll('ñ', 'n')
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static String _singular(String t) {
    if (t.length > 4 && t.endsWith('es')) return t.substring(0, t.length - 2);
    if (t.length > 3 && t.endsWith('s')) return t.substring(0, t.length - 1);
    return t;
  }

  static List<String> tokens(String value) => normalize(value)
      .split(' ')
      .where((t) => t.isNotEmpty && !_stopWords.contains(t))
      .map(_singular)
      .toList();

  /// Palabra del tipo de producto: la primera del nombre ("Pantalón Levi"
  /// → "pantalon").
  static String head(String productName) {
    final t = tokens(productName);
    return t.isEmpty ? '' : t.first;
  }

  /// Palabras que distinguen el producto de otros del mismo tipo.
  static List<String> distinguishing(String productName) =>
      tokens(productName).skip(1).toList();

  static bool _sameWord(String a, String b) {
    if (a == b) return true;
    // Errores de dictado de una letra ("Levy" ↔ "Levi"), solo por
    // sustitución: "polo" no debe confundirse con "apolo".
    if (a.length >= 4 && a.length == b.length) {
      var diff = 0;
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i] && ++diff > 1) return false;
      }
      return true;
    }
    return false;
  }

  /// true si [text] nombra este producto y no solo su tipo.
  static bool isNamedIn(String productName, String text) {
    final textTokens = tokens(text);
    final dist = distinguishing(productName);
    if (dist.isEmpty) {
      // El producto se llama igual que su tipo ("Camisa"): basta el tipo.
      final h = head(productName);
      return textTokens.any((t) => _sameWord(t, h));
    }
    return dist.any((d) => textTokens.any((t) => _sameWord(t, d)));
  }

  /// Cuántas de las palabras que distinguen al producto aparecen en [text].
  static ({int matched, int total}) score(String productName, String text) {
    final textTokens = tokens(text);
    final dist = distinguishing(productName);
    if (dist.isEmpty) {
      final h = head(productName);
      return (
        matched: textTokens.any((t) => _sameWord(t, h)) ? 1 : 0,
        total: 1,
      );
    }
    final matched = dist
        .where((d) => textTokens.any((t) => _sameWord(t, d)))
        .length;
    return (matched: matched, total: dist.length);
  }

  /// Entre los productos de un mismo tipo, cuál nombró el usuario.
  /// - Devuelve el elegido cuando está claro ("pantalones Levi", o
  ///   "Jingo" + "rojo" → el Jingo rojo, que es más específico que el Jingo).
  /// - Devuelve varias opciones cuando dijo algo que calza con más de uno
  ///   ("pantalón Jingo" existiendo Jingo y Jingo rojo).
  /// - Devuelve vacío si solo dijo el tipo.
  static ({int? chosen, List<int> options}) pick(
    List<String> productNames,
    String text,
  ) {
    final full = <int>[];
    final partial = <int>[];
    for (var i = 0; i < productNames.length; i++) {
      final sc = score(productNames[i], text);
      if (sc.matched == 0) continue;
      (sc.matched == sc.total ? full : partial).add(i);
    }
    if (full.isEmpty && partial.isEmpty) {
      return (chosen: null, options: const []);
    }
    if (partial.isEmpty) {
      if (full.length == 1) return (chosen: full.first, options: const []);
      // Varios calzan por completo: gana el más específico si los demás
      // son una versión más corta del mismo (Jingo ⊂ Jingo rojo).
      final best = full.reduce(
        (a, b) =>
            distinguishing(productNames[a]).length >=
                distinguishing(productNames[b]).length
            ? a
            : b,
      );
      final bestTokens = distinguishing(productNames[best]);
      final contained = full.every(
        (i) =>
            i == best ||
            distinguishing(productNames[i]).every(bestTokens.contains),
      );
      if (contained) return (chosen: best, options: const []);
    }
    return (chosen: null, options: [...full, ...partial]);
  }
}
