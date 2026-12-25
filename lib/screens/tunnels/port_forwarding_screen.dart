import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../i18n/strings.g.dart';
import '../../models/port_forwarding_rule.dart';
import '../../models/saved_tunnel_rule.dart';
import '../../models/ssh_profile.dart';
import '../../providers/anonymize_provider.dart';
import '../../providers/profiles_provider.dart';
import '../../providers/saved_tunnels_provider.dart';
import '../../services/app/identity_anonymizer.dart';
import '../../theme/theme.dart';
import '../../widgets/tunnels/saved_tunnel_sheet.dart';
import '../../widgets/ui/app_card.dart';
import '../../widgets/ui/app_divider.dart';
import '../../widgets/ui/app_notifications.dart';
import '../../widgets/ui/app_sheet.dart';
import '../../widgets/ui/bar_icon_button.dart';
import '../../widgets/ui/confirm_dialog.dart';
import '../../widgets/ui/empty_state.dart';
import '../../widgets/ui/large_title_scaffold.dart';
import '../../widgets/ui/section_header.dart';

class PortForwardingScreen extends ConsumerWidget {
  const PortForwardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final tunnelState = ref.watch(savedTunnelsProvider);
    final profiles = ref.watch(profilesProvider).value ?? const <SshProfile>[];
    final anonymize = ref.watch(anonymizeProvider);
    final tunnels = tunnelState.tunnels;

    return LargeTitleScaffold(
      title: t.portForwarding.title,
      actions: [
        BarIconButton(
          icon: PhosphorIconsRegular.plus,
          tooltip: t.portForwarding.addRule,
          onPressed: () => _addRule(context, ref),
        ),
      ],
      bodyBuilder: (context, controller, gutter) => ListView(
        controller: controller,
        padding: gutter.add(
          const EdgeInsets.fromLTRB(
            AppTheme.space20,
            AppTheme.space8,
            AppTheme.space20,
            AppTheme.space24,
          ),
        ),
        children: [
          if (tunnels.isEmpty)
            EmptyStatePanel(
              icon: PhosphorIconsRegular.arrowsLeftRight,
              title: t.portForwarding.noRulesYet,
              subtitle:
                  'Create a rule, pick an SSH host, and double-click to run it in the background.',
              action: FilledButton(
                onPressed: () => _addRule(context, ref),
                child: Text(t.portForwarding.addRule),
              ),
            )
          else ...[
            SectionHeader(
              'Tunnels',
              hint:
                  'Double-click or double-tap a rule to toggle in background',
            ),
            const SizedBox(height: AppTheme.space10),
            AppCard.fields(
              children: [
                for (final (i, item) in tunnels.indexed) ...[
                  if (i > 0) const AppDivider(),
                  _TunnelRow(
                    saved: item,
                    profiles: profiles,
                    anonymize: anonymize,
                    status:
                        tunnelState.statuses[item.id] ?? TunnelStatus.idle,
                    errorMessage: tunnelState.errors[item.id],
                    activeProfileId: tunnelState.activeProfileIds[item.id],
                    onDoubleTap: () =>
                        _toggleTunnel(context, ref, item, profiles),
                    onEdit: () => _editRule(context, ref, item),
                    onDelete: () => _deleteRule(context, ref, item),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _addRule(BuildContext context, WidgetRef ref) async {
    final created = await showSavedTunnelSheet(context);
    if (created == null) return;
    await ref.read(savedTunnelsProvider.notifier).addTunnel(created);
  }

  Future<void> _editRule(
    BuildContext context,
    WidgetRef ref,
    SavedTunnelRule existing,
  ) async {
    final updated = await showSavedTunnelSheet(context, existing: existing);
    if (updated == null) return;
    await ref.read(savedTunnelsProvider.notifier).updateTunnel(updated);
  }

  Future<void> _deleteRule(
    BuildContext context,
    WidgetRef ref,
    SavedTunnelRule item,
  ) async {
    final t = Translations.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: t.common.delete,
      message: item.rule.displayName,
      confirmLabel: t.common.delete,
      destructive: true,
    );
    if (!confirmed) return;
    await ref.read(savedTunnelsProvider.notifier).deleteTunnel(item.id);
  }

  Future<void> _toggleTunnel(
    BuildContext context,
    WidgetRef ref,
    SavedTunnelRule item,
    List<SshProfile> profiles,
  ) async {
    final notifier = ref.read(savedTunnelsProvider.notifier);
    final status =
        ref.read(savedTunnelsProvider).statuses[item.id] ?? TunnelStatus.idle;
    if (status == TunnelStatus.active || status == TunnelStatus.starting) {
      await notifier.stopTunnel(item.id);
      return;
    }

    SshProfile? chosen;
    if (item.profileId != null) {
      chosen = profiles.cast<SshProfile?>().firstWhere(
        (p) => p?.id == item.profileId,
        orElse: () => null,
      );
    }

    if (chosen == null) {
      if (profiles.isEmpty) {
        if (context.mounted) {
          AppNotifications.error(context, 'Add an SSH machine first.');
        }
        return;
      }
      if (!context.mounted) return;
      chosen = await _pickProfileSheet(context, ref, profiles);
      if (chosen == null) return;
    }

    unawaited(notifier.startTunnel(item.id, overrideProfile: chosen));
  }

  Future<SshProfile?> _pickProfileSheet(
    BuildContext context,
    WidgetRef ref,
    List<SshProfile> profiles,
  ) {
    final anonymize = ref.read(anonymizeProvider);
    return showAppSheet<SshProfile>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.space20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Select SSH Host',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppTheme.space12),
              AppCard.fields(
                children: [
                  for (final (i, p) in profiles.indexed) ...[
                    if (i > 0) const AppDivider(),
                    ListTile(
                      title: Text(
                        anonymize
                            ? IdentityAnonymizer.anonymize(p.name)
                            : p.name,
                      ),
                      subtitle: Text(
                        anonymize
                            ? IdentityAnonymizer.anonymize(p.host)
                            : '${p.username}@${p.host}:${p.port}',
                        style: context.colors.monoSmall,
                      ),
                      onTap: () => Navigator.of(context).pop(p),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TunnelRow extends StatelessWidget {
  const _TunnelRow({
    required this.saved,
    required this.profiles,
    required this.anonymize,
    required this.status,
    required this.onDoubleTap,
    required this.onEdit,
    required this.onDelete,
    this.errorMessage,
    this.activeProfileId,
  });

  final SavedTunnelRule saved;
  final List<SshProfile> profiles;
  final bool anonymize;
  final TunnelStatus status;
  final String? errorMessage;
  final String? activeProfileId;
  final VoidCallback onDoubleTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final effectiveProfileId = activeProfileId ?? saved.profileId;
    final hostProfile = profiles.cast<SshProfile?>().firstWhere(
      (p) => p?.id == effectiveProfileId,
      orElse: () => null,
    );
    final hostLabel = hostProfile == null
        ? 'No host'
        : (anonymize
              ? IdentityAnonymizer.anonymize(hostProfile.name)
              : hostProfile.name);

    final rule = saved.rule;
    final routeText = rule.type == ForwardType.local
        ? 'L:${rule.localPort} → ${rule.remoteHost}:${rule.remotePort}'
        : 'R:${rule.remotePort} → ${rule.localHost}:${rule.localPort}';

    final (statusLabel, statusBg, statusFg) = switch (status) {
      TunnelStatus.active => ('Active', colors.successHighlight, colors.success),
      TunnelStatus.starting => (
        'Starting…',
        colors.primaryHighlight,
        colors.primary,
      ),
      TunnelStatus.error => ('Error', colors.errorHighlight, colors.error),
      TunnelStatus.idle => ('Idle', colors.surfaceOffset, colors.textTertiary),
    };

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: onDoubleTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.space14,
          vertical: AppTheme.space12,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          rule.displayName,
                          style: Theme.of(context).textTheme.bodyLarge,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: AppTheme.space8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTheme.space8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceOffset,
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusSm,
                          ),
                        ),
                        child: Text(
                          hostLabel,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: colors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(routeText, style: colors.monoSmall),
                  if (status == TunnelStatus.error && errorMessage != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      errorMessage!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.error,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppTheme.space8),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.space10,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: statusBg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                statusLabel,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: statusFg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: AppTheme.space4),
            IconButton(
              icon: const Icon(PhosphorIconsRegular.pencilSimple, size: 18),
              tooltip: Translations.of(context).common.edit,
              onPressed: onEdit,
            ),
            IconButton(
              icon: const Icon(PhosphorIconsRegular.trash, size: 18),
              tooltip: Translations.of(context).common.delete,
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
