import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';

import '../providers/chat_sessions_provider.dart';
import '../providers/secretary_chat_provider.dart';

/// Historial de conversaciones del secretario: lista por actividad reciente,
/// retomar sesión y archivar.
class ChatSessionsScreen extends ConsumerStatefulWidget {
  const ChatSessionsScreen({super.key});

  @override
  ConsumerState<ChatSessionsScreen> createState() => _ChatSessionsScreenState();
}

class _ChatSessionsScreenState extends ConsumerState<ChatSessionsScreen>
    with AppBarConfigMixin {
  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(title: 'Conversaciones', showBackButton: true);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(chatSessionsProvider);

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: AppColors.bgSurface,
            border: Border(top: BorderSide(color: AppColors.borderDefault)),
          ),
          child: FilledButton.icon(
            key: const ValueKey('cs_nueva'),
            onPressed: () {
              ref.read(secretaryChatProvider.notifier).startNewSession();
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.add_comment_outlined),
            label: const Text('Nueva conversación'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
        ),
      ),
      body: sessionsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: DsBanner(
            title: 'No se pudieron cargar las conversaciones',
            message: '$e',
            tone: DsTone.danger,
            icon: Icons.error_outline,
          ),
        ),
        data: (sessions) {
          if (sessions.isEmpty) {
            return const Center(
              child: DsEmptyState(
                title: 'Sin conversaciones',
                description:
                    'Tus conversaciones con el secretario aparecerán aquí.',
                icon: Icons.forum_outlined,
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            itemCount: sessions.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final session = sessions[index];
              return DsListRow(
                key: ValueKey('cs_sesion_${session.id}'),
                title: session.title,
                subtitle:
                    '${_formatDate(session.lastMessageAt)} · '
                    '${session.messageCount} mensajes',
                leading: const DsIconTile(
                  Icons.chat_bubble_outline,
                  tone: DsTone.brand,
                ),
                trailing: IconButton(
                  tooltip: 'Archivar ${session.title}',
                  icon: const Icon(Icons.archive_outlined),
                  onPressed: () => _archive(context, ref, session),
                ),
                onTap: () {
                  ref
                      .read(secretaryChatProvider.notifier)
                      .openSession(session.id);
                  Navigator.of(context).pop();
                },
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _archive(
    BuildContext context,
    WidgetRef ref,
    ChatSession session,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Archivar conversación'),
        content: Text('¿Archivar "${session.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Archivar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final db = ref.read(driftDatabaseProvider);
    await db.secretaryDao.updateSessionMeta(session.id, status: 'archived');

    // Si era la sesión abierta en el chat, empezar una nueva.
    final chatState = ref.read(secretaryChatProvider);
    if (chatState.sessionId == session.id) {
      ref.read(secretaryChatProvider.notifier).startNewSession();
    }
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(dt.year, dt.month, dt.day);
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (day == today) return 'Hoy $hh:$mm';
    if (day == today.subtract(const Duration(days: 1))) return 'Ayer $hh:$mm';
    return '${dt.day.toString().padLeft(2, '0')}/'
        '${dt.month.toString().padLeft(2, '0')}/${dt.year} $hh:$mm';
  }
}
