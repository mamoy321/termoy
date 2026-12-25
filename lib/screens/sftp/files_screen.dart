import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../models/active_session.dart';
import '../../models/ssh_profile.dart';
import '../../providers/anonymize_provider.dart';
import '../../providers/profiles_provider.dart';
import '../../providers/ssh_session_manager_provider.dart';
import '../../services/app/identity_anonymizer.dart';
import '../../services/ssh/ssh_service.dart';
import '../../theme/theme.dart';
import '../../utils/platform_info.dart';
import '../../widgets/sftp/sftp_browser_view.dart';
import '../../widgets/ui/app_card.dart';
import '../../widgets/ui/app_divider.dart';
import '../../widgets/ui/empty_state.dart';
import '../../widgets/ui/glass_surface.dart';
import '../../widgets/ui/large_title_scaffold.dart';
import '../../widgets/ui/section_header.dart';

class FilesScreen extends ConsumerStatefulWidget {
  const FilesScreen({super.key});

  @override
  ConsumerState<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends ConsumerState<FilesScreen> {
  final Map<String, SshService> _services = {};
  final Map<String, ActiveSessionView> _sessions = {};
  final Set<String> _connecting = {};
  final Map<String, String> _errors = {};
  String? _selectedProfileId;

  @override
  void dispose() {
    for (final service in _services.values) {
      unawaited(service.disconnect());
    }
    _services.clear();
    _sessions.clear();
    super.dispose();
  }

  Future<void> _selectHost(SshProfile profile) async {
    setState(() {
      _selectedProfileId = profile.id;
      _errors.remove(profile.id);
    });

    final existingService = _services[profile.id];
    if (existingService != null && existingService.isAlive) {
      return;
    }

    if (_connecting.contains(profile.id)) return;
    setState(() => _connecting.add(profile.id));

    final manager = ref.read(sshSessionManagerProvider);
    final service = SshService();
    try {
      await service.connectSocket(
        profile,
        onHostKeyPrompt: manager.hostKeyPrompt,
        onKeyboardInteractive: manager.keyboardInteractivePrompt,
      );
      if (!mounted) {
        unawaited(service.disconnect());
        return;
      }
      final session = ActiveSessionView(
        id: 'files-${profile.id}',
        profile: profile,
        connectedAt: DateTime.now(),
        sshService: service,
      );
      setState(() {
        _services[profile.id] = service;
        _sessions[profile.id] = session;
        _connecting.remove(profile.id);
      });
    } catch (e) {
      unawaited(service.disconnect());
      if (!mounted) return;
      setState(() {
        _connecting.remove(profile.id);
        _errors[profile.id] = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _disconnectHost(String profileId) {
    final service = _services.remove(profileId);
    _sessions.remove(profileId);
    if (service != null) {
      unawaited(service.disconnect());
    }
    setState(() {
      if (_selectedProfileId == profileId) {
        _selectedProfileId = _sessions.keys.isNotEmpty
            ? _sessions.keys.first
            : null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final profiles = ref.watch(profilesProvider).value ?? const <SshProfile>[];
    final anonymize = ref.watch(anonymizeProvider);
    final wide = isWideLayout(context);

    if (!wide) {
      return _buildMobileLayout(profiles, anonymize);
    }

    return _buildDesktopLayout(profiles, anonymize);
  }

  Widget _buildDesktopLayout(List<SshProfile> profiles, bool anonymize) {
    final colors = context.colors;
    final openIds = _sessions.keys.toList();

    return Column(
      children: [
        GlassSurface(
          opacity: colors.isDark ? 0.8 : 0.82,
          border: Border(bottom: BorderSide(color: colors.surfaceBorder)),
          child: SizedBox(
            height: 44,
            child: Row(
              children: [
                const SizedBox(width: AppTheme.space14),
                Icon(
                  PhosphorIconsRegular.folderOpen,
                  size: 16,
                  color: colors.primary,
                ),
                const SizedBox(width: AppTheme.space8),
                Text(
                  'Files (SFTP)',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(width: AppTheme.space16),
                Expanded(
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: openIds.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(width: AppTheme.space4),
                    itemBuilder: (context, index) {
                      final id = openIds[index];
                      final session = _sessions[id]!;
                      final selected = id == _selectedProfileId;
                      final label = anonymize
                          ? IdentityAnonymizer.anonymize(session.profile.name)
                          : session.profile.name;
                      return Center(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusSm,
                          ),
                          onTap: () => setState(() => _selectedProfileId = id),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppTheme.space10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? colors.primaryHighlight
                                  : colors.surfaceOffset,
                              borderRadius: BorderRadius.circular(
                                AppTheme.radiusSm,
                              ),
                              border: Border.all(
                                color: selected
                                    ? colors.primary.withValues(alpha: 0.4)
                                    : colors.surfaceBorder,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  label,
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(
                                        color: selected
                                            ? colors.primary
                                            : colors.textSecondary,
                                      ),
                                ),
                                const SizedBox(width: AppTheme.space6),
                                GestureDetector(
                                  onTap: () => _disconnectHost(id),
                                  child: Icon(
                                    PhosphorIconsRegular.x,
                                    size: 13,
                                    color: colors.textTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: Row(
            children: [
              SizedBox(
                width: 220,
                child: GlassSurface(
                  opacity: colors.isDark ? 0.65 : 0.72,
                  border: Border(right: BorderSide(color: colors.surfaceBorder)),
                  child: _HostSidebar(
                    profiles: profiles,
                    anonymize: anonymize,
                    selectedId: _selectedProfileId,
                    connectedIds: _sessions.keys.toSet(),
                    connectingIds: _connecting,
                    onSelect: _selectHost,
                  ),
                ),
              ),
              Expanded(child: _buildMainPane(profiles)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMobileLayout(List<SshProfile> profiles, bool anonymize) {
    final selectedId = _selectedProfileId;
    if (selectedId != null) {
      final profile = profiles.cast<SshProfile?>().firstWhere(
        (p) => p?.id == selectedId,
        orElse: () => null,
      );
      if (profile != null) {
        final label = anonymize
            ? IdentityAnonymizer.anonymize(profile.name)
            : profile.name;
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(PhosphorIconsRegular.arrowLeft),
              onPressed: () => setState(() => _selectedProfileId = null),
            ),
            title: Text(label),
            actions: [
              if (_sessions.containsKey(profile.id))
                IconButton(
                  icon: const Icon(PhosphorIconsRegular.plugs),
                  tooltip: 'Disconnect',
                  onPressed: () => _disconnectHost(profile.id),
                ),
            ],
          ),
          body: _buildMainPane(profiles),
        );
      }
    }

    return LargeTitleScaffold(
      title: 'Files (SFTP)',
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
          if (profiles.isEmpty)
            const EmptyStatePanel(
              icon: PhosphorIconsRegular.folderOpen,
              title: 'No SSH machines yet',
              subtitle: 'Add a machine in Home to browse its files over SFTP.',
            )
          else ...[
            const SectionHeader('Hosts'),
            const SizedBox(height: AppTheme.space10),
            AppCard.fields(
              children: [
                for (final (i, p) in profiles.indexed) ...[
                  if (i > 0) const AppDivider(),
                  ListTile(
                    leading: Icon(
                      PhosphorIconsRegular.hardDrives,
                      color: _sessions.containsKey(p.id)
                          ? context.colors.success
                          : context.colors.textSecondary,
                    ),
                    title: Text(
                      anonymize ? IdentityAnonymizer.anonymize(p.name) : p.name,
                    ),
                    subtitle: Text(
                      anonymize
                          ? IdentityAnonymizer.anonymize(p.host)
                          : '${p.username}@${p.host}:${p.port}',
                      style: context.colors.monoSmall,
                    ),
                    trailing: const Icon(PhosphorIconsRegular.caretRight),
                    onTap: () => _selectHost(p),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMainPane(List<SshProfile> profiles) {
    final id = _selectedProfileId;
    if (id == null) {
      return EmptyStatePanel(
        icon: PhosphorIconsRegular.folderOpen,
        title: 'Select a host',
        subtitle:
            'Choose an SSH machine on the left to browse, upload, and edit files over SFTP.',
      );
    }

    if (_connecting.contains(id)) {
      return const Center(child: CircularProgressIndicator());
    }

    final error = _errors[id];
    if (error != null) {
      final profile = profiles.cast<SshProfile?>().firstWhere(
        (p) => p?.id == id,
        orElse: () => null,
      );
      return EmptyStatePanel(
        icon: PhosphorIconsRegular.warningCircle,
        tone: EmptyStateTone.error,
        title: 'Connection failed',
        subtitle: error,
        action: profile == null
            ? null
            : FilledButton(
                onPressed: () => _selectHost(profile),
                child: const Text('Retry'),
              ),
      );
    }

    final session = _sessions[id];
    if (session == null) {
      return const SizedBox.shrink();
    }

    return SftpBrowserView(
      key: ValueKey('sftp-files-$id'),
      session: session,
    );
  }
}

class _HostSidebar extends StatelessWidget {
  const _HostSidebar({
    required this.profiles,
    required this.anonymize,
    required this.selectedId,
    required this.connectedIds,
    required this.connectingIds,
    required this.onSelect,
  });

  final List<SshProfile> profiles;
  final bool anonymize;
  final String? selectedId;
  final Set<String> connectedIds;
  final Set<String> connectingIds;
  final ValueChanged<SshProfile> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListView(
      padding: const EdgeInsets.all(AppTheme.space12),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.space8,
            vertical: AppTheme.space6,
          ),
          child: Text(
            'HOSTS',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.textTertiary,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (profiles.isEmpty)
          Padding(
            padding: const EdgeInsets.all(AppTheme.space8),
            child: Text(
              'No machines',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.textTertiary,
              ),
            ),
          )
        else
          for (final p in profiles)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                onTap: () => onSelect(p),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.space10,
                    vertical: AppTheme.space8,
                  ),
                  decoration: BoxDecoration(
                    color: selectedId == p.id
                        ? colors.primaryHighlight
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        PhosphorIconsRegular.hardDrives,
                        size: 16,
                        color: selectedId == p.id
                            ? colors.primary
                            : colors.textSecondary,
                      ),
                      const SizedBox(width: AppTheme.space8),
                      Expanded(
                        child: Text(
                          anonymize
                              ? IdentityAnonymizer.anonymize(p.name)
                              : p.name,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: selectedId == p.id
                                ? colors.primary
                                : colors.textPrimary,
                            fontWeight: selectedId == p.id
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                      if (connectingIds.contains(p.id))
                        const SizedBox(
                          width: 10,
                          height: 10,
                          child: CircularProgressIndicator(strokeWidth: 1.5),
                        )
                      else if (connectedIds.contains(p.id))
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: colors.success,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
