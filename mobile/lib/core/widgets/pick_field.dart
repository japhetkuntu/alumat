import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// One choice in a [PickField].
class PickOption<T> {
  const PickOption(this.value, this.label);

  final T value;
  final String label;
}

/// A form field that opens a list to pick from: long lists (years, programmes) read better in a
/// sheet than in a dropdown on a phone.
class PickField<T> extends StatelessWidget {
  const PickField({
    required this.label,
    required this.value,
    required this.options,
    required this.selected,
    required this.onPicked,
    required this.sheetTitle,
    this.error,
    super.key,
  });

  final String label;

  /// What shows in the field; null when nothing is picked yet.
  final String? value;
  final List<PickOption<T>> options;
  final T? selected;
  final ValueChanged<T?> onPicked;
  final String sheetTitle;
  final String? error;

  Future<void> _open(BuildContext context) async {
    final picked = await showPickSheet(
      context,
      title: sheetTitle,
      options: options,
      selected: selected,
    );
    if (picked != null) onPicked(picked.value);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Semantics(
      button: true,
      label: label,
      value: value,
      child: InkWell(
        onTap: () => _open(context),
        child: InputDecorator(
          isEmpty: value == null,
          decoration: InputDecoration(
            labelText: label,
            errorText: error,
            suffixIcon: const Icon(Icons.expand_more),
          ),
          child: Text(value ?? '', style: Theme.of(context).textTheme.bodyLarge),
        ),
      ),
    ),
  );
}

/// Opens the list a [PickField] uses, for any control that picks one of several options. Returns
/// the option picked, or null when the sheet is dismissed.
Future<PickOption<T>?> showPickSheet<T>(
  BuildContext context, {
  required String title,
  required List<PickOption<T>> options,
  T? selected,
}) => showModalBottomSheet<PickOption<T>>(
  context: context,
  isScrollControlled: true,
  builder: (context) => _PickSheet(title: title, options: options, selected: selected),
);

class _PickSheet<T> extends StatelessWidget {
  const _PickSheet({required this.title, required this.options, required this.selected});

  final String title;
  final List<PickOption<T>> options;
  final T? selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
              child: Text(title, style: theme.textTheme.titleLarge),
            ),
            const Divider(height: 1, color: AppColors.border),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (context, i) {
                  final o = options[i];
                  final isSelected = o.value == selected && selected != null;
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    title: Text(o.label),
                    selected: isSelected,
                    trailing: isSelected ? const Icon(Icons.check) : null,
                    onTap: () => Navigator.pop(context, o),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
