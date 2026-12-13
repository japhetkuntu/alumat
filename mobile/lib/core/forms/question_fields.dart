import 'dart:io';

import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/forms/question.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/pick_field.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// The institution's questions, as form fields: [details] first, then [delivery] under its own heading.
/// Text, long text, number, date, a choice from a list, and a file (photo or document).
class QuestionFields extends StatefulWidget {
  const QuestionFields({
    required this.details,
    required this.answers,
    required this.onChanged,
    this.delivery = const [],
    this.missing,
    super.key,
  });

  final List<Question> details;
  final List<Question> delivery;
  final Answers answers;
  final ValueChanged<Answers> onChanged;

  /// A required question the member tried to pay without answering.
  final Question? missing;

  @override
  State<QuestionFields> createState() => _QuestionFieldsState();
}

class _QuestionFieldsState extends State<QuestionFields> {
  final Map<String, TextEditingController> _text = {};
  final Map<String, GlobalKey> _places = {};

  @override
  void didUpdateWidget(QuestionFields old) {
    super.didUpdateWidget(old);
    // When a question is newly marked as missing, bring it into view.
    final missing = widget.missing;
    if (missing != null && missing != old.missing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final delivery = !widget.details.contains(missing);
        final target = _places[Answers.fileKey(delivery, missing.key)]?.currentContext;
        if (target != null && target.mounted) {
          Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 250),
            alignment: 0.2,
          );
        }
      });
    }
  }

  Widget _placed(Question f, bool delivery) =>
      KeyedSubtree(key: _places.putIfAbsent(f.key, GlobalKey.new), child: _field(f, delivery));

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controller(Question f, bool delivery) => _text.putIfAbsent(
    Answers.fileKey(delivery, f.key),
    () => TextEditingController(text: widget.answers.valueOf(f, delivery: delivery)),
  );

  void _set(Question f, String? value, {required bool delivery}) =>
      widget.onChanged(widget.answers.withValue(f, value, delivery: delivery));

  String? _error(Question f) =>
      f == widget.missing ? (f.isFile ? 'Add this to continue' : 'Fill this in to continue') : null;

  String _label(Question f) => f.required ? f.label : '${f.label} (optional)';

  Future<void> _pickDate(Question f, bool delivery) async {
    final now = DateTime.now();
    final current = DateTime.tryParse(widget.answers.valueOf(f, delivery: delivery) ?? '');
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(now.year - 100),
      lastDate: DateTime(now.year + 5),
      helpText: f.label,
    );
    if (picked != null) _set(f, DateFormat('yyyy-MM-dd').format(picked), delivery: delivery);
  }

  /// Files the shop can be sent: PDFs, Word documents and pictures, small enough to upload on a phone connection.
  static const _documentTypes = XTypeGroup(
    label: 'Documents and pictures',
    extensions: ['pdf', 'doc', 'docx', 'jpg', 'jpeg', 'png', 'heic'],
    mimeTypes: [
      'application/pdf',
      'application/msword',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'image/jpeg',
      'image/png',
      'image/heic',
    ],
    uniformTypeIdentifiers: [
      'com.adobe.pdf',
      'com.microsoft.word.doc',
      'org.openxmlformats.wordprocessingml.document',
      'public.image',
    ],
  );

  static const int _maxFileBytes = 10 * 1024 * 1024;

  Future<void> _pickFile(Question f, bool delivery) async {
    final source = await showModalBottomSheet<_FileSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, _FileSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from your photos'),
              onTap: () => Navigator.pop(context, _FileSource.photos),
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Choose a document'),
              subtitle: const Text('PDF, Word or a picture, up to 10 MB'),
              onTap: () => Navigator.pop(context, _FileSource.document),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final String? path;
    if (source == _FileSource.document) {
      path = (await openFile(acceptedTypeGroups: const [_documentTypes]))?.path;
    } else {
      path = (await ImagePicker().pickImage(
        source: source == _FileSource.camera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 2000,
        imageQuality: 85,
      ))?.path;
    }
    if (path == null || !mounted) return;
    if (File(path).lengthSync() > _maxFileBytes) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That file is over 10 MB. Choose a smaller one.')),
      );
      return;
    }
    _set(f, path, delivery: delivery);
  }

  Widget _field(Question f, bool delivery) {
    final theme = Theme.of(context);
    final value = widget.answers.valueOf(f, delivery: delivery);
    final help = f.helpText == null || f.helpText!.isEmpty ? null : f.helpText;
    switch (f.type) {
      case 'Select':
        return PickField<String>(
          label: _label(f),
          value: value,
          selected: value,
          sheetTitle: f.label,
          error: _error(f),
          options: [for (final o in f.options) PickOption(o, o)],
          onPicked: (v) => _set(f, v, delivery: delivery),
        );
      case 'Date':
        final date = DateTime.tryParse(value ?? '');
        return Padding(
          padding: const EdgeInsets.only(bottom: Gap.lg),
          child: Semantics(
            button: true,
            label: _label(f),
            value: date == null ? null : Format.date(date),
            excludeSemantics: true,
            child: InkWell(
              onTap: () => _pickDate(f, delivery),
              child: InputDecorator(
                isEmpty: date == null,
                decoration: InputDecoration(
                  labelText: _label(f),
                  helperText: help,
                  helperMaxLines: 3,
                  errorText: _error(f),
                  suffixIcon: const Icon(Icons.event_outlined),
                ),
                child: Text(date == null ? '' : DateFormat('EEEE d MMMM y').format(date)),
              ),
            ),
          ),
        );
      case 'File':
        return Padding(
          padding: const EdgeInsets.only(bottom: Gap.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_label(f), style: theme.textTheme.bodyMedium),
              if (help != null) Text(help, style: theme.textTheme.bodySmall),
              const SizedBox(height: Gap.sm),
              if (value == null)
                OutlinedButton.icon(
                  onPressed: () => _pickFile(f, delivery),
                  icon: const Icon(Icons.attach_file, size: 18),
                  label: const Text('Add a file'),
                )
              else
                Row(
                  children: [
                    Icon(
                      isPicture(value) ? Icons.image_outlined : Icons.description_outlined,
                      size: 20,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: Text(
                        isPicture(value) ? 'Photo added' : fileName(value),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: () => _pickFile(f, delivery),
                      child: const Text('Change'),
                    ),
                    TextButton(
                      onPressed: () => _set(f, null, delivery: delivery),
                      child: const Text('Remove'),
                    ),
                  ],
                ),
              if (_error(f) != null)
                Padding(
                  padding: const EdgeInsets.only(top: Gap.xs),
                  child: Text(
                    _error(f)!,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                  ),
                ),
            ],
          ),
        );
      default:
        final number = f.type == 'Number';
        final long = f.type == 'TextArea';
        return Padding(
          padding: const EdgeInsets.only(bottom: Gap.lg),
          child: TextField(
            controller: _controller(f, delivery),
            minLines: long ? 3 : 1,
            maxLines: long ? 6 : 1,
            keyboardType: number
                ? const TextInputType.numberWithOptions(decimal: true)
                : long
                ? TextInputType.multiline
                : TextInputType.text,
            inputFormatters: number ? [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))] : null,
            textCapitalization: number ? TextCapitalization.none : TextCapitalization.sentences,
            onChanged: (v) => _set(f, v.trim(), delivery: delivery),
            decoration: InputDecoration(
              labelText: _label(f),
              helperText: help,
              helperMaxLines: 3,
              errorText: _error(f),
              alignLabelWithHint: long,
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final f in widget.details) _placed(f, false),
        if (widget.delivery.isNotEmpty) ...[
          if (widget.details.isNotEmpty) ...[
            const SizedBox(height: Gap.xs),
            Text('Delivery', style: theme.textTheme.titleSmall),
            const SizedBox(height: Gap.md),
          ],
          for (final f in widget.delivery) _placed(f, true),
        ],
      ],
    );
  }
}

enum _FileSource { camera, photos, document }

/// The name a picked file shows as: the last part of its path.
String fileName(String path) => path.split(RegExp(r'[/\\]')).last;

/// Whether a picked file is a picture, by its extension.
bool isPicture(String path) =>
    RegExp(r'\.(jpe?g|png|heic|gif|webp)$', caseSensitive: false).hasMatch(path);
