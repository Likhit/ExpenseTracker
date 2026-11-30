import 'package:material_ui/material_ui.dart';

import '../../data/storage/file_sync.dart';
import '../../data/storage/jsonl_storable.dart';
import '../../models/ids.dart';
import '../../services/ledger_state.dart';
import '../format/conflict_fields.dart';

/// Blocks the app until every sync conflict has been decided.
///
/// Each conflict shows its two versions next to each other with the differing
/// fields highlighted. The versions are labelled by where they are stored, not
/// by device: which device's edit ends up in the conflict copy is up to the
/// sync service.
class ConflictScreen extends StatefulWidget {
  final List<EntityConflict> conflicts;
  final Map<AccountId, String> accountPaths;

  /// Applies the choices. Completes with null when nothing is left to decide
  /// (this screen is about to be removed), else with why the user is still
  /// here.
  final Future<String?> Function(Map<EntityConflict, ConflictChoice>) onResolve;

  const ConflictScreen({
    required this.conflicts,
    required this.accountPaths,
    required this.onResolve,
    super.key,
  });

  @override
  State<ConflictScreen> createState() => _ConflictScreenState();
}

class _ConflictScreenState extends State<ConflictScreen> {
  final _choices = <EntityConflict, ConflictChoice>{};
  bool _applying = false;
  String? _message;

  int get _decided => widget.conflicts.where(_choices.containsKey).length;

  void _chooseAll(ConflictChoice choice) => setState(() {
        for (final conflict in widget.conflicts) {
          _choices[conflict] = choice;
        }
      });

  Future<void> _apply() async {
    setState(() {
      _applying = true;
      _message = null;
    });
    String? message;
    try {
      message = await widget.onResolve({
        for (final conflict in widget.conflicts) conflict: _choices[conflict]!,
      });
      if (message == null) return;
    } catch (e) {
      message = 'Could not save your choices: $e';
    }
    if (!mounted) return;
    setState(() {
      _applying = false;
      _message = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = widget.conflicts.length;
    return Scaffold(
      appBar: AppBar(title: const Text('Resolve sync conflicts')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '$total ${total == 1 ? 'entry was' : 'entries were'} changed in two '
            'places. Choose which version to keep before continuing.',
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed:
                    _applying ? null : () => _chooseAll(ConflictChoice.ours),
                child: const Text('Keep all current'),
              ),
              OutlinedButton(
                onPressed:
                    _applying ? null : () => _chooseAll(ConflictChoice.theirs),
                child: const Text('Keep all from copy'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final conflict in widget.conflicts)
            _ConflictCard(
              conflict: conflict,
              accountPaths: widget.accountPaths,
              choice: _choices[conflict],
              onChoose: _applying
                  ? null
                  : (choice) => setState(() => _choices[conflict] = choice),
            ),
        ],
      ),
      bottomNavigationBar: Material(
        elevation: 3,
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_message case final message?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(message,
                      style: TextStyle(color: theme.colorScheme.error)),
                ),
              Row(
                children: [
                  Expanded(child: Text('$_decided of $total decided')),
                  FilledButton(
                    onPressed: _applying || _decided < total ? null : _apply,
                    child: Text(_applying ? 'Applying…' : 'Apply'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConflictCard extends StatelessWidget {
  final EntityConflict conflict;
  final Map<AccountId, String> accountPaths;
  final ConflictChoice? choice;
  final ValueChanged<ConflictChoice>? onChoose;

  const _ConflictCard({
    required this.conflict,
    required this.accountPaths,
    required this.choice,
    required this.onChoose,
  });

  @override
  Widget build(BuildContext context) {
    final ours = conflictFields(conflict.ours, accountPaths);
    final theirs = conflictFields(conflict.theirs, accountPaths);
    final differing = {
      for (final label in ours.keys)
        if (ours[label] != theirs[label]) label,
    };

    Widget version(ConflictChoice value, String label, JsonlEntity entity,
            Map<String, String> fields) =>
        _VersionPanel(
          label: label,
          changed: lastChanged(entity),
          // Fields blank on both sides are just noise.
          fields: {
            for (final MapEntry(:key, :value) in fields.entries)
              if (value != '—' || differing.contains(key)) key: value,
          },
          differing: differing,
          selected: choice == value,
          onTap: onChoose == null ? null : () => onChoose!(value),
        );

    final current = version(
        ConflictChoice.ours, 'Current version', conflict.ours, ours);
    final copy = version(
        ConflictChoice.theirs, 'Conflict copy', conflict.theirs, theirs);

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(entityKind(conflict.ours),
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth >= 480
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: current),
                      const SizedBox(width: 12),
                      Expanded(child: copy),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [current, const SizedBox(height: 8), copy],
                  ),
          ),
        ],
      ),
    );
  }
}

class _VersionPanel extends StatelessWidget {
  final String label;
  final String changed;
  final Map<String, String> fields;
  final Set<String> differing;
  final bool selected;
  final VoidCallback? onTap;

  const _VersionPanel({
    required this.label,
    required this.changed,
    required this.fields,
    required this.differing,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: Card.outlined(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? colors.primary : colors.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: selected ? colors.primary : colors.outline,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(label, style: theme.textTheme.titleSmall)),
                  ],
                ),
                Text('Changed $changed', style: theme.textTheme.bodySmall),
                for (final MapEntry(:key, :value) in fields.entries)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: differing.contains(key)
                          ? colors.tertiaryContainer
                          : null,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(key, style: theme.textTheme.labelSmall),
                        Text(
                          value,
                          style: differing.contains(key)
                              ? TextStyle(
                                  color: colors.onTertiaryContainer,
                                  fontWeight: FontWeight.w600)
                              : null,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
