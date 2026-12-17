import 'package:basalt/basalt.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';

/// Reads "1 h 20 min" style input from two fields. Returns null when the total is out of range.
int? parseHoursMinutes(String hours, String minutes, {int min = 1, int max = 24 * 60 - 1}) {
  final h = hours.trim().isEmpty ? 0 : int.tryParse(hours.trim());
  final m = minutes.trim().isEmpty ? 0 : int.tryParse(minutes.trim());
  if (h == null || m == null || h < 0 || m < 0 || m > 59) return null;
  final total = h * 60 + m;
  if (total < min || total > max) return null;
  return total;
}

/// A centred dialog to type an exact time in hours and minutes (for example 1 h 20 min, or 7 min).
Future<int?> showDurationInput(
  BuildContext context, {
  required String title,
  required int initial,
  int min = 1,
  int max = 24 * 60 - 1,
}) {
  return showDialog<int>(
    context: context,
    builder: (_) => _DurationDialog(title: title, initial: initial, min: min, max: max),
  );
}

class _DurationDialog extends StatefulWidget {
  const _DurationDialog({required this.title, required this.initial, required this.min, required this.max});

  final String title;
  final int initial;
  final int min;
  final int max;

  @override
  State<_DurationDialog> createState() => _DurationDialogState();
}

class _DurationDialogState extends State<_DurationDialog> {
  late final _hours = TextEditingController(text: '${widget.initial ~/ 60}');
  late final _minutes = TextEditingController(text: '${widget.initial % 60}');
  late final _hoursFocus = _selectAllOnFocus(_hours);
  late final _minutesFocus = _selectAllOnFocus(_minutes);
  String? _error;

  /// Typing replaces the old number. The fields hold two digits, so without this a full field ignores typing.
  FocusNode _selectAllOnFocus(TextEditingController c) {
    final node = FocusNode();
    node.addListener(() {
      if (node.hasFocus) c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length);
    });
    return node;
  }

  @override
  void dispose() {
    _hoursFocus.dispose();
    _minutesFocus.dispose();
    _hours.dispose();
    _minutes.dispose();
    super.dispose();
  }

  void _save() {
    final v = parseHoursMinutes(_hours.text, _minutes.text, min: widget.min, max: widget.max);
    if (v == null) {
      setState(() => _error = 'Enter between ${fmtMinutes(widget.min)} and ${fmtMinutes(widget.max)} (minutes 0–59).');
      return;
    }
    Navigator.pop(context, v);
  }

  Widget _field(TextEditingController c, FocusNode focus, String label, {bool autofocus = false}) => Expanded(
        child: TextField(
          controller: c,
          focusNode: focus,
          autofocus: autofocus,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
          textAlign: TextAlign.center,
          decoration: InputDecoration(labelText: label),
          onSubmitted: (_) => _save(),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.basalt;
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _field(_hours, _hoursFocus, 'Hours'),
              const SizedBox(width: Gap.md),
              _field(_minutes, _minutesFocus, 'Minutes', autofocus: true),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: Gap.sm),
            Text(_error!, style: BasaltType.caption.copyWith(color: p.danger)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: _save, child: const Text('Set')),
      ],
    );
  }
}

/// A big duration with fine steps (−5, −1, +1, +5 minutes); tapping the number opens [showDurationInput].
class DurationStepper extends StatelessWidget {
  const DurationStepper({
    super.key,
    required this.minutes,
    required this.onChanged,
    required this.dialogTitle,
    this.min = 1,
    this.max = 24 * 60 - 1,
    this.large = true,
  });

  final int minutes;
  final ValueChanged<int> onChanged;
  final String dialogTitle;
  final int min;
  final int max;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final p = context.basalt;
    Widget step(int delta) {
      final label = delta > 0 ? '+$delta' : '−${-delta}';
      final next = (minutes + delta).clamp(min, max);
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: OutlinedButton(
            onPressed: next == minutes ? null : () => onChanged(next),
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), padding: EdgeInsets.zero),
            child: Text(label, semanticsLabel: '${delta > 0 ? 'Add' : 'Remove'} ${delta.abs()} ${delta.abs() == 1 ? 'minute' : 'minutes'}'),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label: '${fmtMinutes(minutes)}. Tap to type an exact time',
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.md),
            onTap: () async {
              final v = await showDurationInput(context, title: dialogTitle, initial: minutes, min: min, max: max);
              if (v != null) onChanged(v);
            },
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Gap.sm),
                child: Column(
                  children: [
                    Text(fmtMinutes(minutes), style: (large ? BasaltType.hero : BasaltType.title).copyWith(color: p.text)),
                    Text('Tap to type an exact time', style: BasaltType.caption.copyWith(color: p.accent)),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: Gap.sm),
        Row(children: [step(-5), step(-1), step(1), step(5)]),
      ],
    );
  }
}
