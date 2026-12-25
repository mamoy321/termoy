import 'package:shared_preferences/shared_preferences.dart';

import '../../models/saved_tunnel_rule.dart';
import 'write_queue.dart';

class TunnelStorage {
  static const String _tunnelsKey = 'saved_tunnels';
  static final WriteQueue _writes = WriteQueue();

  Future<List<SavedTunnelRule>> loadTunnels() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getStringList(_tunnelsKey) ?? <String>[];
    final tunnels = <SavedTunnelRule>[];
    for (final entry in raw) {
      try {
        tunnels.add(SavedTunnelRule.decode(entry));
      } catch (_) {}
    }
    tunnels.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return tunnels;
  }

  Future<void> saveTunnels(List<SavedTunnelRule> tunnels) async {
    final preferences = await SharedPreferences.getInstance();
    final sorted = [...tunnels]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    await preferences.setStringList(
      _tunnelsKey,
      SavedTunnelRule.encodeList(sorted),
    );
  }

  Future<void> addTunnel(SavedTunnelRule tunnel) => _writes.run(() async {
    final tunnels = await loadTunnels();
    tunnels.add(tunnel);
    await saveTunnels(tunnels);
  });

  Future<void> updateTunnel(SavedTunnelRule tunnel) => _writes.run(() async {
    final tunnels = await loadTunnels();
    final index = tunnels.indexWhere((item) => item.id == tunnel.id);
    if (index == -1) {
      throw StateError('Tunnel not found.');
    }
    tunnels[index] = tunnel;
    await saveTunnels(tunnels);
  });

  Future<void> deleteTunnel(String tunnelId) => _writes.run(() async {
    final tunnels = await loadTunnels();
    tunnels.removeWhere((item) => item.id == tunnelId);
    await saveTunnels(tunnels);
  });
}
