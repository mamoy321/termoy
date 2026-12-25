import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../i18n/strings.g.dart';
import '../../models/port_forwarding_rule.dart';
import '../../models/saved_tunnel_rule.dart';
import '../../models/ssh_profile.dart';
import '../../providers/anonymize_provider.dart';
import '../../providers/profiles_provider.dart';
import '../../services/app/identity_anonymizer.dart';
import '../../theme/theme.dart';
import '../ui/app_card.dart';
import '../ui/app_dropdown.dart';
import '../ui/app_form_field.dart';
import '../ui/app_sheet.dart';
import '../ui/section_header.dart';
import '../ui/segmented_switch.dart';

Future<SavedTunnelRule?> showSavedTunnelSheet(
  BuildContext context, {
  SavedTunnelRule? existing,
}) {
  return showAppSheet<SavedTunnelRule>(
    context,
    builder: (context) => _SavedTunnelSheet(existing: existing),
  );
}

class _SavedTunnelSheet extends ConsumerStatefulWidget {
  const _SavedTunnelSheet({this.existing});

  final SavedTunnelRule? existing;

  @override
  ConsumerState<_SavedTunnelSheet> createState() => _SavedTunnelSheetState();
}

class _SavedTunnelSheetState extends ConsumerState<_SavedTunnelSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _localPortCtrl;
  late final TextEditingController _targetHostCtrl;
  late final TextEditingController _targetPortCtrl;
  late ForwardType _type;
  String? _profileId;

  @override
  void initState() {
    super.initState();
    final r = widget.existing?.rule;
    _type = r?.type ?? ForwardType.local;
    _profileId = widget.existing?.profileId;
    _nameCtrl = TextEditingController(text: r?.name ?? '');
    if (_type == ForwardType.local) {
      _localPortCtrl = TextEditingController(
        text: r != null ? '${r.localPort}' : '',
      );
      _targetHostCtrl = TextEditingController(
        text: r?.remoteHost ?? '127.0.0.1',
      );
      _targetPortCtrl = TextEditingController(
        text: r != null ? '${r.remotePort}' : '',
      );
    } else {
      _localPortCtrl = TextEditingController(
        text: r != null ? '${r.remotePort}' : '',
      );
      _targetHostCtrl = TextEditingController(text: r?.localHost ?? '127.0.0.1');
      _targetPortCtrl = TextEditingController(
        text: r != null ? '${r.localPort}' : '',
      );
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _localPortCtrl.dispose();
    _targetHostCtrl.dispose();
    _targetPortCtrl.dispose();
    super.dispose();
  }

  String? _validatePort(String? value, Translations t) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return t.common.required;
    final parsed = int.tryParse(v);
    if (parsed == null || parsed < 1 || parsed > 65535) {
      return t.common.invalid;
    }
    return null;
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final listenPort = int.parse(_localPortCtrl.text.trim());
    final targetHost = _targetHostCtrl.text.trim();
    final targetPort = int.parse(_targetPortCtrl.text.trim());
    final nameText = _nameCtrl.text.trim();
    final now = DateTime.now();

    final rule = PortForwardingRule(
      id: widget.existing?.rule.id ?? const Uuid().v4(),
      name: nameText.isEmpty ? null : nameText,
      type: _type,
      localPort: _type == ForwardType.local ? listenPort : targetPort,
      remoteHost: _type == ForwardType.local ? targetHost : '0.0.0.0',
      remotePort: _type == ForwardType.local ? targetPort : listenPort,
      localHost: _type == ForwardType.local ? 'localhost' : targetHost,
      createdAt: widget.existing?.rule.createdAt ?? now,
    );

    Navigator.of(context).pop(
      SavedTunnelRule(
        rule: rule,
        profileId: _profileId,
        updatedAt: now,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final pf = t.portForwarding;
    final profiles = ref.watch(profilesProvider).value ?? const <SshProfile>[];
    final anonymize = ref.watch(anonymizeProvider);

    final validProfileId = profiles.any((p) => p.id == _profileId)
        ? _profileId
        : null;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppTheme.space20,
        AppTheme.space14,
        AppTheme.space20,
        MediaQuery.viewInsetsOf(context).bottom + AppTheme.space20,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.existing == null ? pf.addRule : pf.editRule,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppTheme.space16),
            SectionHeader('SSH Host'),
            const SizedBox(height: AppTheme.space8),
            AppDropdown<String?>(
              value: validProfileId,
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Ask when starting'),
                ),
                for (final p in profiles)
                  DropdownMenuItem<String?>(
                    value: p.id,
                    child: Text(
                      anonymize
                          ? IdentityAnonymizer.anonymize(p.name)
                          : '${p.name} (${p.host})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _profileId = v),
            ),
            const SizedBox(height: AppTheme.space16),
            SectionHeader(pf.modeSection),
            const SizedBox(height: AppTheme.space8),
            SegmentedSwitch<ForwardType>(
              segments: [
                SwitchSegment(value: ForwardType.local, label: pf.localForward),
                SwitchSegment(
                  value: ForwardType.remote,
                  label: pf.remoteForward,
                ),
              ],
              selected: _type,
              onChanged: (v) => setState(() => _type = v),
            ),
            const SizedBox(height: AppTheme.space16),
            SectionHeader(pf.detailsSection),
            const SizedBox(height: AppTheme.space8),
            AppCard(
              padding: const EdgeInsets.all(AppTheme.space14),
              child: Column(
                children: [
                  AppFormField(
                    controller: _nameCtrl,
                    label: pf.name,
                    hint: 'Postgres, Web UI…',
                  ),
                  const SizedBox(height: AppTheme.space12),
                  AppFormField(
                    controller: _localPortCtrl,
                    label: _type == ForwardType.local
                        ? pf.localPort
                        : pf.remotePortLabel,
                    hint: '5432',
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    validator: (v) => _validatePort(v, t),
                  ),
                  const SizedBox(height: AppTheme.space12),
                  AppFormField(
                    controller: _targetHostCtrl,
                    label: _type == ForwardType.local
                        ? pf.remoteHost
                        : pf.localHostLabel,
                    hint: '127.0.0.1',
                    validator: (v) =>
                        (v?.trim().isEmpty ?? true) ? t.common.required : null,
                  ),
                  const SizedBox(height: AppTheme.space12),
                  AppFormField(
                    controller: _targetPortCtrl,
                    label: _type == ForwardType.local
                        ? pf.remotePort
                        : pf.localPortTargetLabel,
                    hint: '5432',
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    validator: (v) => _validatePort(v, t),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppTheme.space20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(t.common.cancel),
                ),
                const SizedBox(width: AppTheme.space8),
                FilledButton(
                  onPressed: _save,
                  child: Text(t.common.save),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
