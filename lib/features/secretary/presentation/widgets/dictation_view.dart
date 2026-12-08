import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';

import '../../voice/dictation_controller.dart';
import 'draft_table_card.dart';

/// Vista del modo dictado: la tabla temporal crece en vivo arriba mientras
/// abajo se ve el micrófono, la transcripción parcial y el último ack.
class DictationView extends ConsumerWidget {
  const DictationView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dictation = ref.watch(dictationProvider);

    final (micIcon, micColor, statusLabel) = switch (dictation.phase) {
      DictationPhase.listening => (
        Icons.mic,
        AppColors.iconBrand,
        'Escuchando… decí "listo" para terminar',
      ),
      DictationPhase.processing => (
        Icons.more_horiz,
        AppColors.iconInfo,
        'Procesando…',
      ),
      DictationPhase.paused => (
        Icons.mic_off,
        AppColors.iconMuted,
        'En pausa. Tocá el micrófono para seguir.',
      ),
    };

    // Sin AppBar propio: esta vista reemplaza el body dentro de la misma
    // ruta /secretary, así que el header compartido (MainLayout) ya está
    // arriba. El cierre se hace con un control propio (ícono "X"), no con
    // el back del header, porque cerrar acá descarta el borrador dictado.
    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Cerrar (descarta el dictado)',
                    icon: const Icon(Icons.close),
                    onPressed: () => ref
                        .read(dictationProvider.notifier)
                        .stop(discardDraft: true),
                  ),
                  Expanded(
                    child: Text(
                      dictation.draftType == 'venta'
                          ? 'Dictando venta'
                          : 'Dictando entrada',
                      style: AppTypography.titleMedium.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: dictation.draftId == null
                  ? const Center(child: CircularProgressIndicator())
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: DraftTableCard(draftId: dictation.draftId!),
                    ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              decoration: BoxDecoration(
                color: AppColors.bgSurface,
                border: Border(top: BorderSide(color: AppColors.borderDefault)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (dictation.error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: DsBanner(
                          title: 'Algo salió mal',
                          message: dictation.error!,
                          tone: DsTone.danger,
                          icon: Icons.error_outline,
                        ),
                      )
                    else if (dictation.phase == DictationPhase.listening &&
                        dictation.partialText.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          dictation.partialText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      )
                    else if (dictation.lastAck.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          dictation.lastAck,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.labelLarge.copyWith(
                            color: AppColors.textBrand,
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            statusLabel,
                            style: AppTypography.bodySmall.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        if (dictation.pendingFallbacks > 0) ...[
                          SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.iconInfo,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${dictation.pendingFallbacks}',
                            style: AppTypography.bodySmall.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        TextButton.icon(
                          onPressed: () => ref
                              .read(dictationProvider.notifier)
                              .stop(discardDraft: true),
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Cancelar'),
                        ),
                        Semantics(
                          button: true,
                          label: dictation.phase == DictationPhase.paused
                              ? 'Reanudar micrófono'
                              : 'Pausar micrófono',
                          child: GestureDetector(
                            key: const ValueKey('dv_mic'),
                            onTap: () =>
                                ref.read(dictationProvider.notifier).tapMic(),
                            child: CircleAvatar(
                              radius: 34,
                              backgroundColor: micColor.withValues(alpha: 0.15),
                              child: Icon(micIcon, size: 32, color: micColor),
                            ),
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: () =>
                              ref.read(dictationProvider.notifier).finish(),
                          icon: const Icon(Icons.check),
                          label: const Text('Listo'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
