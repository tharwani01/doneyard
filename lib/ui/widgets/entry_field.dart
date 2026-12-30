import 'package:material_ui/material_ui.dart';

/// The only text field in the app.
///
/// It asks the keyboard not to learn from what is typed, because habit names
/// and notes can be private. A test checks that no other field is used.
class EntryField extends StatelessWidget {
  const EntryField({
    required this.controller,
    required this.label,
    this.hint,
    this.error,
    this.helper,
    this.number = false,
    this.lines = 1,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? error;
  final String? helper;
  final bool number;

  /// The most lines it grows to before it scrolls.
  final int lines;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: autofocus,
    enableIMEPersonalizedLearning: false,
    keyboardType: number
        ? const TextInputType.numberWithOptions(decimal: true)
        : lines > 1
        ? TextInputType.multiline
        : TextInputType.text,
    textCapitalization: TextCapitalization.sentences,
    minLines: 1,
    maxLines: lines,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      errorText: error,
      helperText: helper,
    ),
  );
}
