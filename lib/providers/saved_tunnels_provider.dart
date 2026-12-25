import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/port_forwarding_rule.dart';
import '../models/saved_tunnel_rule.dart';
import '../models/ssh_profile.dart';
import '../services/ssh/ssh_service.dart';
import '../services/ssh/ssh_session_manager.dart';
import '../services/storage/tunnel_storage.dart';
import 'profiles_provider.dart';
import 'ssh_session_manager_provider.dart';

class SavedTunnelsState {
  const SavedTunnelsState({
    this.tunnels = const [],
    this.statuses = const {},
    this.errors = const {},
    this.activeProfileIds = const {},
  });

  final List<SavedTunnelRule> tunnels;
  final Map<String, TunnelStatus> statuses;
  final Map<String, String> errors;
  final Map<String, String> activeProfileIds;

  int get activeCount =>
      statuses.values.where((s) => s == TunnelStatus.active).length;

  SavedTunnelsState copyWith({
    List<SavedTunnelRule>? tunnels,
    Map<String, TunnelStatus>? statuses,
    Map<String, String>? errors,
    Map<String, String>? activeProfileIds,
  }) {
    return SavedTunnelsState(
      tunnels: tunnels ?? this.tunnels,
      statuses: statuses ?? this.statuses,
      errors: errors ?? this.errors,
      activeProfileIds: activeProfileIds ?? this.activeProfileIds,
    );
  }
}

final savedTunnelsProvider =
    NotifierProvider<SavedTunnelsNotifier, SavedTunnelsState>(
      SavedTunnelsNotifier.new,
    );

class SavedTunnelsNotifier extends Notifier<SavedTunnelsState> {
  final TunnelStorage _storage = TunnelStorage();
  final Map<String, SshService> _services = {};
  final Map<String, Completer<SshService>> _connecting = {};
  late final SshSessionManager _manager;
  bool _disposed = false;

  @override
  SavedTunnelsState build() {
    _disposed = false;
    _manager = ref.read(sshSessionManagerProvider);
    ref.onDispose(() {
      _disposed = true;
      for (final service in _services.values) {
        unawaited(service.disconnect());
      }
      _services.clear();
    });
    unawaited(_load());
    return const SavedTunnelsState();
  }

  Future<void> _load() async {
    final loaded = await _storage.loadTunnels();
    if (_disposed) return;
    state = state.copyWith(tunnels: loaded);
  }

  Future<void> reload() => _load();

  Future<void> addTunnel(SavedTunnelRule tunnel) async {
    await _storage.addTunnel(tunnel);
    await _load();
  }

  Future<void> updateTunnel(SavedTunnelRule tunnel) async {
    final currentStatus = state.statuses[tunnel.id];
    if (currentStatus == TunnelStatus.active ||
        currentStatus == TunnelStatus.starting) {
      await stopTunnel(tunnel.id);
    }
    await _storage.updateTunnel(tunnel);
    await _load();
  }

  Future<void> deleteTunnel(String tunnelId) async {
    await stopTunnel(tunnelId);
    await _storage.deleteTunnel(tunnelId);
    await _load();
  }

  Future<void> toggleTunnel(String tunnelId, {SshProfile? overrideProfile}) async {
    final status = state.statuses[tunnelId] ?? TunnelStatus.idle;
    if (status == TunnelStatus.active || status == TunnelStatus.starting) {
      await stopTunnel(tunnelId);
    } else {
      await startTunnel(tunnelId, overrideProfile: overrideProfile);
    }
  }

  Future<void> startTunnel(
    String tunnelId, {
    SshProfile? overrideProfile,
  }) async {
    if (_disposed) return;
    final saved = state.tunnels.cast<SavedTunnelRule?>().firstWhere(
      (t) => t?.id == tunnelId,
      orElse: () => null,
    );
    if (saved == null) return;

    final current = state.statuses[tunnelId];
    if (current == TunnelStatus.active || current == TunnelStatus.starting) {
      return;
    }

    final profiles = ref.read(profilesProvider).value ?? const <SshProfile>[];
    final profile =
        overrideProfile ??
        profiles.cast<SshProfile?>().firstWhere(
          (p) => p?.id == saved.profileId,
          orElse: () => null,
        );

    if (profile == null) {
      _setStatus(
        tunnelId,
        TunnelStatus.error,
        error: 'Select an SSH host first.',
      );
      return;
    }

    _setStatus(tunnelId, TunnelStatus.starting);

    try {
      final service = await _ensureService(profile);
      final rule = saved.rule;
      if (rule.type == ForwardType.local) {
        await service.startLocalForward(
          rule.id,
          rule.localPort,
          rule.remoteHost,
          rule.remotePort,
        );
      } else {
        await service.startRemoteForward(
          rule.id,
          rule.remotePort,
          rule.localHost,
          rule.localPort,
        );
      }

      if (_disposed) return;
      final nextProfiles = Map<String, String>.from(state.activeProfileIds)
        ..[tunnelId] = profile.id;
      final nextErrors = Map<String, String>.from(state.errors)
        ..remove(tunnelId);
      final nextStatuses = Map<String, TunnelStatus>.from(state.statuses)
        ..[tunnelId] = TunnelStatus.active;
      state = state.copyWith(
        statuses: nextStatuses,
        errors: nextErrors,
        activeProfileIds: nextProfiles,
      );
    } catch (e) {
      if (_disposed) return;
      _setStatus(
        tunnelId,
        TunnelStatus.error,
        error: e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<void> stopTunnel(String tunnelId) async {
    final saved = state.tunnels.cast<SavedTunnelRule?>().firstWhere(
      (t) => t?.id == tunnelId,
      orElse: () => null,
    );
    final profileId = state.activeProfileIds[tunnelId] ?? saved?.profileId;
    if (profileId != null) {
      final service = _services[profileId];
      if (service != null && saved != null) {
        if (saved.rule.type == ForwardType.local) {
          service.stopLocalForward(saved.rule.id);
        } else {
          service.stopRemoteForward(saved.rule.id);
        }
      }
    }

    final nextStatuses = Map<String, TunnelStatus>.from(state.statuses)
      ..[tunnelId] = TunnelStatus.idle;
    final nextErrors = Map<String, String>.from(state.errors)
      ..remove(tunnelId);
    final nextProfiles = Map<String, String>.from(state.activeProfileIds)
      ..remove(tunnelId);
    state = state.copyWith(
      statuses: nextStatuses,
      errors: nextErrors,
      activeProfileIds: nextProfiles,
    );

    if (profileId != null) {
      final stillUsed = nextProfiles.values.any((id) => id == profileId);
      if (!stillUsed) {
        final service = _services.remove(profileId);
        if (service != null) {
          unawaited(service.disconnect());
        }
      }
    }
  }

  Future<SshService> _ensureService(SshProfile profile) async {
    final existing = _services[profile.id];
    if (existing != null && existing.isAlive) {
      return existing;
    }
    final pending = _connecting[profile.id];
    if (pending != null) {
      return pending.future;
    }

    final completer = Completer<SshService>();
    _connecting[profile.id] = completer;

    final service = SshService();
    try {
      await service.connectSocket(
        profile,
        onHostKeyPrompt: _manager.hostKeyPrompt,
        onKeyboardInteractive: _manager.keyboardInteractivePrompt,
      );
      _services[profile.id] = service;
      completer.complete(service);
      return service;
    } catch (e) {
      unawaited(service.disconnect());
      completer.completeError(e);
      rethrow;
    } finally {
      _connecting.remove(profile.id);
    }
  }

  void _setStatus(String tunnelId, TunnelStatus status, {String? error}) {
    final nextStatuses = Map<String, TunnelStatus>.from(state.statuses)
      ..[tunnelId] = status;
    final nextErrors = Map<String, String>.from(state.errors);
    if (error != null) {
      nextErrors[tunnelId] = error;
    } else {
      nextErrors.remove(tunnelId);
    }
    state = state.copyWith(statuses: nextStatuses, errors: nextErrors);
  }
}
