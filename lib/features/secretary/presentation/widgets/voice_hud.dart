import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';

import '../../voice/voice_session_controller.dart';
import '../providers/secretary_chat_provider.dart';

/// Barra del modo voz: reemplaza el campo de texto al pie del chat, así la
/// conversación sigue visible arriba. Muestra la transcripción en vivo, un
/// orbe animado con el nivel de voz y los controles (terminar, manos libres).
/// Tap en el orbe: escuchando → enviar ya; hablando → interrumpir;
/// en pausa → volver a escuchar.
class VoiceBar extends ConsumerWidget {
  const VoiceBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final voice = ref.watch(voiceSessionProvider);
    final runningTool = ref.watch(
      secretaryChatProvider.select((c) => c.runningTool),
    );
    final notifier = ref.read(voiceSessionProvider.notifier);

    final status = switch (voice.phase) {
      VoicePhase.listening when !voice.micReady => 'Un momento…',
      VoicePhase.listening => 'Te escucho · toca el círculo para enviar',
      VoicePhase.thinking =>
        runningTool != null ? 'Consultando datos…' : 'Pensando…',
      VoicePhase.speaking => 'Respondiendo · toca para interrumpir',
      VoicePhase.idle => 'En pausa · toca el círculo para hablar',
    };

    final transcript =
        voice.error ??
        (voice.phase == VoicePhase.listening ||
                voice.phase == VoicePhase.thinking
            ? voice.partialText
            : '');

    return Container(
      key: const ValueKey('sc_voice_bar'),
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        border: Border(top: BorderSide(color: AppColors.borderDefault)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                alignment: Alignment.bottomCenter,
                child: transcript.isEmpty
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SizedBox(
                          width: double.infinity,
                          child: Text(
                            transcript,
                            key: const ValueKey('vb_transcripcion'),
                            textAlign: TextAlign.center,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodyLarge.copyWith(
                              color: voice.error != null
                                  ? AppColors.bgDanger
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
              ),
              Row(
                children: [
                  _RoundAction(
                    key: const ValueKey('vb_cerrar'),
                    tooltip: 'Terminar modo voz',
                    icon: Icons.close,
                    onTap: notifier.stop,
                  ),
                  Expanded(
                    child: Center(
                      child: GestureDetector(
                        key: const ValueKey('vb_orbe'),
                        onTap: notifier.tapMic,
                        child: _VoiceOrb(
                          phase:
                              voice.phase == VoicePhase.listening &&
                                  !voice.micReady
                              ? VoicePhase.thinking
                              : voice.phase,
                          level: voice.soundLevel,
                        ),
                      ),
                    ),
                  ),
                  _RoundAction(
                    key: const ValueKey('vb_manos_libres'),
                    tooltip: voice.handsFree
                        ? 'Manos libres: activado'
                        : 'Manos libres: desactivado',
                    icon: voice.handsFree
                        ? Icons.all_inclusive
                        : Icons.touch_app_outlined,
                    selected: voice.handsFree,
                    onTap: notifier.toggleHandsFree,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                status,
                key: const ValueKey('vb_estado'),
                textAlign: TextAlign.center,
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.selected = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        style: IconButton.styleFrom(
          backgroundColor: selected
              ? AppColors.bgBrandSubtle
              : AppColors.bgSurfaceMuted,
          foregroundColor: selected
              ? AppColors.iconBrand
              : AppColors.textSecondary,
        ),
        icon: Icon(icon),
      ),
    );
  }
}

/// Orbe central: degradado de marca con ondas que se expanden mientras
/// escucha (más grandes cuanto más fuerte se habla), anillo girando mientras
/// piensa y pulso suave mientras responde.
class _VoiceOrb extends StatefulWidget {
  const _VoiceOrb({required this.phase, required this.level});

  final VoicePhase phase;
  final double level;

  @override
  State<_VoiceOrb> createState() => _VoiceOrbState();
}

class _VoiceOrbState extends State<_VoiceOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  // Suaviza el nivel del micrófono para que el orbe no tiemble.
  double _level = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const size = 96.0;
    const core = 60.0;
    final phase = widget.phase;
    final idle = phase == VoicePhase.idle;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final target = phase == VoicePhase.listening
            ? widget.level.clamp(0.0, 1.0)
            : 0.0;
        _level += (target - _level) * 0.25;
        final t = _controller.value;

        final coreScale = switch (phase) {
          VoicePhase.listening => 1.0 + _level * 0.18,
          VoicePhase.speaking => 1.0 + 0.06 * math.sin(t * 2 * math.pi),
          _ => 1.0,
        };

        return SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (phase == VoicePhase.listening || phase == VoicePhase.speaking)
                for (final offset in const [0.0, 0.5])
                  _Ripple(
                    progress: (t + offset) % 1.0,
                    base: core,
                    max: size,
                    strength: phase == VoicePhase.listening
                        ? 0.35 + _level * 0.65
                        : 0.35,
                  ),
              if (phase == VoicePhase.thinking)
                SizedBox(
                  width: core + 14,
                  height: core + 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: AppColors.teal500,
                    backgroundColor: AppColors.teal100,
                  ),
                ),
              Transform.scale(
                scale: coreScale,
                child: Container(
                  width: core,
                  height: core,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: idle
                        ? const LinearGradient(
                            colors: [AppColors.gray300, AppColors.gray400],
                          )
                        : LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            transform: GradientRotation(t * 2 * math.pi),
                            colors: const [
                              AppColors.teal200,
                              AppColors.teal500,
                              AppColors.teal700,
                            ],
                          ),
                    boxShadow: idle
                        ? null
                        : [
                            BoxShadow(
                              color: AppColors.teal500.withValues(alpha: 0.35),
                              blurRadius: 14 + _level * 16,
                              spreadRadius: 1 + _level * 3,
                            ),
                          ],
                  ),
                  child: Icon(
                    switch (phase) {
                      VoicePhase.listening => Icons.graphic_eq,
                      VoicePhase.thinking => Icons.auto_awesome,
                      VoicePhase.speaking => Icons.volume_up,
                      VoicePhase.idle => Icons.mic_none,
                    },
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Ripple extends StatelessWidget {
  const _Ripple({
    required this.progress,
    required this.base,
    required this.max,
    required this.strength,
  });

  final double progress;
  final double base;
  final double max;
  final double strength;

  @override
  Widget build(BuildContext context) {
    final d = base + (max - base) * progress;
    return Container(
      width: d,
      height: d,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.teal500.withValues(
          alpha: (1 - progress) * 0.28 * strength,
        ),
      ),
    );
  }
}
