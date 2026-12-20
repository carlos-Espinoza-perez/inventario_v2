import 'package:drift/drift.dart';
import 'package:inventario_v2/core/constants/app_enums.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/db/models/sales_requests.dart';
import 'package:uuid/uuid.dart';

class ExistingClientMatch {
  final String id;
  final String nombre;
  final double deudaPendiente;
  final int facturasPendientes;
  final DateTime? ultimaFechaVenta;
  final String? celular;
  final bool esCoincidenciaExacta;

  const ExistingClientMatch({
    required this.id,
    required this.nombre,
    required this.deudaPendiente,
    this.facturasPendientes = 0,
    this.ultimaFechaVenta,
    this.celular,
    this.esCoincidenciaExacta = false,
  });
}

class SalesRepository {
  SalesRepository(this._db);

  static const _finalConsumerName = 'Consumidor final (sin nombre)';

  final AppDatabase _db;

  Future<VentaCompletaResult> registrarVentaDesdeCheckout({
    required String cajaSesionId,
    required String? nombreCliente,
    String? clienteId,
    required String saleType,
    required double total,
    required double depositAmount,
    required String bodegaId,
    required List<Map<String, dynamic>> cartItems,
  }) async {
    final sesion = await _db.authDao.getSesionActiva();
    if (sesion == null) {
      throw StateError('No hay una sesion activa para registrar la venta.');
    }

    final currentUser = sesion.userView;
    final now = DateTime.now();
    final clienteName = (nombreCliente ?? '').trim();
    final cliente = await _buildClienteForSale(
      clienteName: clienteName,
      clienteId: clienteId,
      empresaId: currentUser.empresaId,
      usuarioId: currentUser.serverId,
      now: now,
    );
    final ventaId = const Uuid().v4();
    final totalPagado = saleType == 'Contado' ? total : depositAmount;
    final saldoPendiente = saleType == 'Contado'
        ? 0.0
        : (total - depositAmount);

    final detalles = <VentaDetalleInput>[];
    for (final item in cartItems) {
      final productoId = item['id'] as String;
      final cantidad = (item['qty'] as num).toDouble();
      final precio = (item['price'] as num).toDouble();

      final producto = await _db.inventoryDao.getProductoById(productoId);
      detalles.add(
        VentaDetalleInput(
          id: const Uuid().v4(),
          productoId: productoId,
          productoVarianteId: item['variantId'] as String?,
          cantidad: cantidad,
          precioUnitario: precio,
          descuento: 0,
          subTotal: precio * cantidad,
          costoHistoricoCompra: producto?.ultimoCosto ?? 0,
        ),
      );
    }

    final pago = totalPagado > 0
        ? PagoVentaInput(
            id: const Uuid().v4(),
            montoPagado: totalPagado,
            metodoPago: MetodoPago.efectivo.name,
            fechaRegistro: now,
            usuarioRegistroId: currentUser.serverId,
          )
        : null;

    final request = RegistrarVentaCompletaRequest(
      venta: VentasCompanion.insert(
        id: ventaId,
        empresaId: currentUser.empresaId,
        clienteId: cliente.id,
        usuarioId: currentUser.serverId,
        cajaSesionId: cajaSesionId,
        tipoVenta: saleType == 'Contado'
            ? TipoVenta.contado.name
            : TipoVenta.credito.name,
        estadoPago: (saleType == 'Contado' || depositAmount >= total)
            ? EstadoPago.pagado.name
            : EstadoPago.pendiente.name,
        totalVenta: Value(total),
        totalPagado: Value(totalPagado),
        saldoPendiente: Value(saldoPendiente),
        fechaVenta: now,
        estado: const Value(true),
        createdAt: Value(now),
        updatedAt: Value(now),
        syncStatus: const Value('pending_insert'),
      ),
      detalles: detalles,
      pago: pago,
      cliente: cliente.companion,
      bodegaId: bodegaId,
    );

    return _db.salesDao.registrarVentaCompleta(request);
  }

  static String _normalizeName(String value) {
    var s = value.trim().toLowerCase();
    const replacements = {
      'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u',
      'à': 'a', 'è': 'e', 'ì': 'i', 'ò': 'o', 'ù': 'u',
      'ü': 'u', 'ñ': 'n',
    };
    replacements.forEach((k, v) => s = s.replaceAll(k, v));
    return s.replaceAll(RegExp(r'\s+'), ' ');
  }

  Future<List<ExistingClientMatch>> buscarClientesExistentes({
    required String empresaId,
    required String query,
    int limit = 8,
  }) async {
    final normQuery = _normalizeName(query);
    if (normQuery.isEmpty) return const [];

    final normFinalConsumer = _normalizeName(_finalConsumerName);
    final allClients = await (_db.select(_db.clientes)
          ..where(
            (tbl) =>
                tbl.empresaId.equals(empresaId) &
                tbl.estado.equals(true) &
                tbl.fechaEliminacion.isNull(),
          ))
        .get();

    final matching = allClients.where((c) {
      final normName = _normalizeName(c.nombre);
      if (normName == normFinalConsumer) return false;
      return normName == normQuery || normName.contains(normQuery);
    }).toList();

    if (matching.isEmpty) return const [];

    final pendingSales = await (_db.select(_db.ventas)
          ..where(
            (tbl) =>
                tbl.empresaId.equals(empresaId) &
                tbl.estado.equals(true) &
                tbl.fechaEliminacion.isNull() &
                tbl.saldoPendiente.isBiggerThanValue(0),
          ))
        .get();

    final debtByClient = <String, double>{};
    final countByClient = <String, int>{};
    final lastDateByClient = <String, DateTime>{};
    for (final v in pendingSales) {
      debtByClient[v.clienteId] = (debtByClient[v.clienteId] ?? 0.0) + v.saldoPendiente;
      countByClient[v.clienteId] = (countByClient[v.clienteId] ?? 0) + 1;
      final prev = lastDateByClient[v.clienteId];
      if (prev == null || v.fechaVenta.isAfter(prev)) {
        lastDateByClient[v.clienteId] = v.fechaVenta;
      }
    }

    final results = matching
        .map(
          (c) => ExistingClientMatch(
            id: c.id,
            nombre: c.nombre,
            deudaPendiente: debtByClient[c.id] ?? 0.0,
            facturasPendientes: countByClient[c.id] ?? 0,
            ultimaFechaVenta: lastDateByClient[c.id],
            celular: (c.celular ?? '').trim().isNotEmpty ? c.celular!.trim() : null,
            esCoincidenciaExacta: _normalizeName(c.nombre) == normQuery,
          ),
        )
        .toList();

    results.sort((a, b) {
      final aExact = a.esCoincidenciaExacta ? 0 : 1;
      final bExact = b.esCoincidenciaExacta ? 0 : 1;
      if (aExact != bExact) return aExact.compareTo(bExact);
      final debtCmp = b.deudaPendiente.compareTo(a.deudaPendiente);
      if (debtCmp != 0) return debtCmp;
      return a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
    });

    return results.take(limit).toList();
  }

  Future<({String id, ClientesCompanion? companion})> _buildClienteForSale({
    required String clienteName,
    String? clienteId,
    required String empresaId,
    required String usuarioId,
    required DateTime now,
  }) async {
    if (clienteId != null && clienteId.isNotEmpty) {
      final existingById = await (_db.select(_db.clientes)
            ..where(
              (tbl) =>
                  tbl.id.equals(clienteId) &
                  tbl.empresaId.equals(empresaId) &
                  tbl.estado.equals(true) &
                  tbl.fechaEliminacion.isNull(),
            )
            ..limit(1))
          .getSingleOrNull();
      if (existingById != null) {
        return (id: existingById.id, companion: null);
      }
    }

    if (clienteName.isNotEmpty) {
      final newClienteId = const Uuid().v4();
      return (
        id: newClienteId,
        companion: ClientesCompanion.insert(
          id: newClienteId,
          empresaId: empresaId,
          nombre: clienteName,
          celular: const Value(''),
          usuarioRegistroId: Value(usuarioId),
          createdAt: Value(now),
          updatedAt: Value(now),
          syncStatus: const Value('pending_insert'),
        ),
      );
    }

    final existing =
        await (_db.select(_db.clientes)
              ..where(
                (tbl) =>
                    tbl.empresaId.equals(empresaId) &
                    tbl.nombre.equals(_finalConsumerName),
              )
              ..limit(1))
            .getSingleOrNull();

    if (existing != null) {
      return (id: existing.id, companion: null);
    }

    final consumerClienteId = const Uuid().v4();
    return (
      id: consumerClienteId,
      companion: ClientesCompanion.insert(
        id: consumerClienteId,
        empresaId: empresaId,
        nombre: _finalConsumerName,
        celular: const Value(''),
        usuarioRegistroId: Value(usuarioId),
        createdAt: Value(now),
        updatedAt: Value(now),
        syncStatus: const Value('pending_insert'),
      ),
    );
  }
}
