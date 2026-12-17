import 'package:material_ui/material_ui.dart';

class BirthDateField extends StatelessWidget {
  const BirthDateField({
    super.key,
    required this.date,
    required this.onChanged,
    required this.decoration,
    this.enabled = true,
  });

  final DateTime? date;
  final ValueChanged<DateTime?> onChanged;
  final InputDecoration decoration;
  final bool enabled;

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: date ?? DateTime(now.year - 20, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: DateTime(now.year, now.month, now.day),
    );
    if (selected != null && context.mounted) onChanged(selected);
  }

  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: decoration,
    child: Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: enabled ? () => _pickDate(context) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                date == null
                    ? 'Select date'
                    : MaterialLocalizations.of(context).formatMediumDate(date!),
              ),
            ),
          ),
        ),
        if (date != null)
          IconButton(
            tooltip: 'Clear date of birth',
            onPressed: enabled ? () => onChanged(null) : null,
            icon: const Icon(Icons.clear),
          )
        else
          IconButton(
            tooltip: 'Select date of birth',
            onPressed: enabled ? () => _pickDate(context) : null,
            icon: const Icon(Icons.calendar_today_outlined),
          ),
      ],
    ),
  );
}
