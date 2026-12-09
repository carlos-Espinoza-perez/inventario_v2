import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';

import '../../voice/dictation_controller.dart';
import '../../voice/secretary_tts.dart';
import '../../voice/voice_session_controller.dart';
import '../providers/secretary_chat_provider.dart';
import '../widgets/dictation_view.dart';
import '../widgets/draft_table_card.dart';
import '../widgets/markdown_lite.dart';
import '../widgets/voice_hud.dart';

class SecretaryChatScreen extends ConsumerStatefulWidget {
  const SecretaryChatScreen({super.key});

  @override
  ConsumerState<SecretaryChatScreen> createState() =>
      _SecretaryChatScreenState();
}

class _SecretaryChatScreenState extends ConsumerState<SecretaryChatScreen>
    with AppBarConfigMixin {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  final _tts = SecretaryTts();

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Asistente',
          subtitle: 'Pregunta sobre tu negocio',
          showBackButton: true,
          actions: [
            IconButton(
              key: const ValueKey('sc_historial'),
              tooltip: 'Conversaciones anteriores',
              icon: const Icon(Icons.history),
              onPressed: () => context.push('/secretary/history'),
            ),
            PopupMenuButton<String>(
              key: const ValueKey('sc_mas'),
              tooltip: 'Más opciones',
              icon: const Icon(Icons.more_vert),
              onSelected: (value) {
                switch (value) {
                  case 'nueva':
                    ref.read(secretaryChatProvider.notifier).startNewSession();
                  case 'entrada':
                    ref.read(dictationProvider.notifier).start('entrada');
                  case 'venta':
                    ref.read(dictationProvider.notifier).start('venta');
                  case 'prefs':
                    context.push('/secretary/prefs');
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'nueva',
                  child: ListTile(
                    leading: Icon(Icons.add_comment_outlined),
                    title: Text('Nueva conversación'),
                  ),
                ),
                PopupMenuItem(
                  value: 'entrada',
                  child: ListTile(
                    leading: Icon(Icons.move_to_inbox_outlined),
                    title: Text('Dictar entrada'),
                  ),
                ),
                PopupMenuItem(
                  value: 'venta',
                  child: ListTile(
                    leading: Icon(Icons.point_of_sale_outlined),
                    title: Text('Dictar venta'),
                  ),
                ),
                PopupMenuItem(
                  value: 'prefs',
                  child: ListTile(
                    leading: Icon(Icons.tune),
                    title: Text('Preferencias'),
                  ),
                ),
              ],
            ),
          ],
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    _tts.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = preset ?? _inputController.text;
    if (text.trim().isEmpty) return;
    _inputController.clear();
    final reply = await ref
        .read(secretaryChatProvider.notifier)
        .sendMessage(text);

    // Preferencia "leer respuestas": lee la respuesta también en texto.
    if (reply == null || !mounted) return;
    try {
      final prefs = await ref
          .read(chatRepositoryProvider)
          .getOrCreatePreferences();
      if (prefs.autoReadResponses) {
        await _tts.setRate(prefs.ttsRate);
        await _tts.speak(reply);
      }
    } catch (_) {
      // Sin sesión activa: no hay prefs que aplicar.
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(secretaryChatProvider);
    final voiceActive = ref.watch(voiceSessionProvider.select((v) => v.active));
    final dictationActive = ref.watch(
      dictationProvider.select((d) => d.active),
    );
    final sessionId = chatState.sessionId;
    final messagesAsync = sessionId != null
        ? ref.watch(secretaryMessagesProvider(sessionId))
        : const AsyncValue<List<ChatMessage>>.data([]);

    if (dictationActive) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            ref.read(dictationProvider.notifier).stop(discardDraft: true);
          }
        },
        child: const DictationView(),
      );
    }

    // Modo voz: la barra de voz reemplaza al campo de texto y el chat sigue
    // visible. PopScope cierra la voz con el gesto de volver en lugar de
    // salir de la pantalla.
    return PopScope(
      canPop: !voiceActive,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) ref.read(voiceSessionProvider.notifier).stop();
      },
      child: Scaffold(
        backgroundColor: AppColors.bgCanvas,
        body: Column(
          children: [
            Expanded(
              child: messagesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: DsBanner(
                    title: 'No se pudieron cargar los mensajes',
                    message: '$e',
                    tone: DsTone.danger,
                    icon: Icons.error_outline,
                  ),
                ),
                data: (messages) {
                  _scrollToBottom();
                  final showStreaming = chatState.streamingText.isNotEmpty;
                  final showThinking = chatState.isSending && !showStreaming;
                  final itemCount =
                      messages.length +
                      (showStreaming ? 1 : 0) +
                      (showThinking ? 1 : 0);

                  if (itemCount == 0) {
                    return _EmptyChatHint(
                      onSuggestion: chatState.isSending ? null : _send,
                    );
                  }

                  return ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    itemCount: itemCount,
                    itemBuilder: (context, index) {
                      if (index < messages.length) {
                        final m = messages[index];
                        if (m.contentType == 'draft_card' &&
                            m.draftId != null) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (m.content.trim().isNotEmpty)
                                _MessageBubble(
                                  content: m.content,
                                  isUser: false,
                                ),
                              DraftTableCard(draftId: m.draftId!),
                            ],
                          );
                        }
                        return _MessageBubble(
                          content: m.content,
                          isUser: m.role == 'user',
                        );
                      }
                      if (showStreaming) {
                        return _MessageBubble(
                          content: chatState.streamingText,
                          isUser: false,
                        );
                      }
                      return _ThinkingIndicator(tool: chatState.runningTool);
                    },
                  );
                },
              ),
            ),
            if (chatState.error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: DsBanner(
                  title: 'No se pudo enviar',
                  message: chatState.error!,
                  tone: DsTone.danger,
                  icon: Icons.error_outline,
                ),
              ),
            if (voiceActive)
              const VoiceBar()
            else
              Container(
                decoration: BoxDecoration(
                  color: AppColors.bgSurface,
                  border: Border(
                    top: BorderSide(color: AppColors.borderDefault),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('sc_input'),
                            controller: _inputController,
                            minLines: 1,
                            maxLines: 4,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _send(),
                            decoration: InputDecoration(
                              hintText: 'Escribe o toca el micrófono…',
                              filled: true,
                              fillColor: AppColors.bgSurfaceMuted,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(28),
                                borderSide: BorderSide.none,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(28),
                                borderSide: BorderSide.none,
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(28),
                                borderSide: BorderSide(
                                  color: AppColors.bgBrand,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: IconButton.filledTonal(
                            key: const ValueKey('sc_voz'),
                            tooltip: 'Hablar con el asistente',
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.bgBrandSubtle,
                              foregroundColor: AppColors.iconBrand,
                            ),
                            onPressed: chatState.isSending
                                ? null
                                : () => ref
                                      .read(voiceSessionProvider.notifier)
                                      .start(handsFree: true),
                            icon: const Icon(Icons.mic_none),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: IconButton.filled(
                            key: const ValueKey('sc_enviar'),
                            tooltip: 'Enviar',
                            onPressed: chatState.isSending ? null : _send,
                            icon: const Icon(Icons.send_outlined),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final String content;
  final bool isUser;

  const _MessageBubble({required this.content, required this.isUser});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.8,
        ),
        decoration: BoxDecoration(
          color: isUser ? AppColors.bgBrand : AppColors.bgSurface,
          border: isUser ? null : Border.all(color: AppColors.borderDefault),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isUser ? 16 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 16),
          ),
        ),
        // Los mensajes del asistente llegan con markdown básico
        // (**negrita**, viñetas): se renderiza en vez de mostrar los `*`.
        child: isUser
            ? SelectableText(
                content,
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.textOnBrand,
                ),
              )
            : SelectableText.rich(
                markdownLite(
                  content,
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
      ),
    );
  }
}

class _ThinkingIndicator extends StatelessWidget {
  final String? tool;

  const _ThinkingIndicator({this.tool});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Text(
              tool != null ? 'Consultando datos…' : 'Pensando…',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyChatHint extends StatelessWidget {
  const _EmptyChatHint({required this.onSuggestion});

  final ValueChanged<String>? onSuggestion;

  static const _suggestions = [
    (Icons.inventory_2_outlined, '¿Qué productos están por agotarse?'),
    (Icons.bar_chart, '¿Cuánto vendí esta semana?'),
    (Icons.payments_outlined, '¿Qué clientes me deben más?'),
    (Icons.sell_outlined, '¿Cuál es el precio de mis productos más vendidos?'),
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 32, 16, 16),
      children: [
        const Center(
          child: DsIconTile(Icons.auto_awesome, tone: DsTone.brand, size: 64),
        ),
        const SizedBox(height: 20),
        Semantics(
          header: true,
          child: Text(
            '¿En qué te ayudo hoy?',
            textAlign: TextAlign.center,
            style: AppTypography.h2.copyWith(color: AppColors.textPrimary),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Respondo con los datos de tu inventario, ventas y cuentas por cobrar.',
          textAlign: TextAlign.center,
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 28),
        Text(
          'PRUEBA CON',
          style: AppTypography.overline.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < _suggestions.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: DsListRow(
              key: ValueKey('sc_sugerencia_$i'),
              title: _suggestions[i].$2,
              leading: Icon(_suggestions[i].$1, color: AppColors.iconBrand),
              onTap: onSuggestion == null
                  ? null
                  : () => onSuggestion!(_suggestions[i].$2),
            ),
          ),
      ],
    );
  }
}
