import 'dart:io';

import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/features/businesses/data/businesses_repository.dart';
import 'package:alumunion_app/features/businesses/domain/business_models.dart';
import 'package:alumunion_app/features/businesses/presentation/businesses_providers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Starting a listing, or changing the member's own. [existing] is null for a new one.
class BusinessFormScreen extends ConsumerStatefulWidget {
  const BusinessFormScreen({this.existing, super.key});

  final BusinessListing? existing;

  @override
  ConsumerState<BusinessFormScreen> createState() => _BusinessFormScreenState();
}

class _BusinessFormScreenState extends ConsumerState<BusinessFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _location;
  late final TextEditingController _description;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _website;
  late final TextEditingController _other;
  String? _logoPath;
  String? _bannerPath;
  bool _busy = false;
  bool _tried = false;
  String? _error;

  BusinessListing? get _existing => widget.existing;

  @override
  void initState() {
    super.initState();
    // An edit still waiting for review is what the member last sent, so it is what they change.
    final b = _existing;
    final p = b?.pendingChanges;
    String start(String? pending, String? live) => (pending ?? live ?? '').trim();
    _name = TextEditingController(text: start(p?.businessName, b?.businessName));
    _location = TextEditingController(text: start(p?.location, b?.location));
    _description = TextEditingController(text: start(p?.description, b?.description));
    _phone = TextEditingController(text: start(p?.phoneNumber, b?.phoneNumber));
    _email = TextEditingController(text: start(p?.email, b?.email));
    _website = TextEditingController(text: start(p?.websiteUrl, b?.websiteUrl));
    _other = TextEditingController(text: start(p?.externalLinkUrl, b?.externalLinkUrl));
  }

  @override
  void dispose() {
    for (final c in [_name, _location, _description, _phone, _email, _website, _other]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _nameError {
    final n = _name.text.trim().length;
    return n < 2 || n > 120 ? 'Give the business name, up to 120 characters' : null;
  }

  String? get _locationError => _location.text.trim().isEmpty ? 'Say where the business is' : null;

  String? get _descriptionError => _description.text.trim().length < 20
      ? 'Say what the business does, in a sentence or two'
      : null;

  String? get _emailError {
    final e = _email.text.trim();
    if (e.isEmpty) return null;
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e) ? null : 'Enter an email address';
  }

  String? get _contactError => [_phone, _email, _website].every((c) => c.text.trim().isEmpty)
      ? 'Add a phone number, email or website so members can reach you'
      : null;

  /// A bare "example.com" gets https:// in front, as on the web.
  static String _withScheme(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return t;
    return RegExp('^[a-z][a-z0-9+.-]*://', caseSensitive: false).hasMatch(t) ? t : 'https://$t';
  }

  static String? _linkError(TextEditingController c) {
    final link = _withScheme(c.text);
    if (link.isEmpty) return null;
    final uri = Uri.tryParse(link);
    final ok =
        uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.contains('.');
    return ok ? null : 'Enter a web link, for example example.com';
  }

  Future<void> _pick({required bool logo}) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from photos'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: logo ? 800 : 1600,
      maxHeight: logo ? 800 : 1600,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    setState(() => logo ? _logoPath = picked.path : _bannerPath = picked.path);
  }

  Future<void> _send() async {
    setState(() => _tried = true);
    final errors = [
      _nameError,
      _locationError,
      _descriptionError,
      _emailError,
      _linkError(_website),
      _linkError(_other),
      _contactError,
    ];
    if (errors.any((e) => e != null)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final form = BusinessForm(
      businessName: _name.text,
      description: _description.text,
      location: _location.text,
      phoneNumber: _phone.text,
      email: _email.text,
      websiteUrl: _withScheme(_website.text),
      externalLinkUrl: _withScheme(_other.text),
      logoPath: _logoPath,
      bannerPath: _bannerPath,
    );
    final repo = ref.read(businessesRepositoryProvider);
    final existing = _existing;
    try {
      if (existing == null) {
        await repo.submit(form);
      } else {
        await repo.update(existing.id, form);
      }
      ref
        ..invalidate(myBusinessProvider)
        ..invalidate(businessListProvider);
      router.pop();
      messenger.showSnackBar(SnackBar(content: Text(_doneMessage(existing))));
    } on Object catch (e, stack) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = ApiException.messageFor(e, stack);
        });
      }
    }
  }

  static String _doneMessage(BusinessListing? before) => switch (before) {
    null => 'Sent for review. It appears in the directory once an administrator approves it.',
    BusinessListing(isApproved: true) =>
      'Edit sent for review. Members see the current listing until then.',
    BusinessListing(isRejected: true) => 'Sent for review again.',
    _ => 'Saved. It is still waiting for review.',
  };

  String get _buttonLabel => switch (_existing) {
    null => 'Send for review',
    BusinessListing(isApproved: true) => 'Send edit for review',
    BusinessListing(isRejected: true) => 'Send for review again',
    _ => 'Save changes',
  };

  @override
  Widget build(BuildContext context) {
    void changed(String _) => setState(() {});
    final existing = _existing;
    final pending = existing?.pendingChanges;
    InputDecoration field(String label, {String? hint, String? error}) => InputDecoration(
      labelText: label,
      hintText: hint,
      errorText: _tried ? error : null,
      alignLabelWithHint: true,
    );
    return FormPage(
      guard: [_name, _location, _description, _phone, _email, _website, _other],
      guardAlso: _logoPath != null || _bannerPath != null,
      title: existing == null ? 'List your business' : 'Change your listing',
      subtitle: existing?.isApproved ?? false
          ? 'An administrator checks changes before members see them. Until then your listing stays as it is.'
          : 'An administrator checks it before it appears in the directory.',
      children: [
        TextField(
          controller: _name,
          maxLength: 120,
          textCapitalization: TextCapitalization.words,
          onChanged: changed,
          decoration: field(
            'Business name',
            hint: 'e.g. Tarkwa Survey Services',
            error: _nameError,
          ),
        ),
        TextField(
          controller: _location,
          textCapitalization: TextCapitalization.words,
          onChanged: changed,
          decoration: field('Where it is', hint: 'Town, or area and city', error: _locationError),
        ),
        const SizedBox(height: Gap.md),
        TextField(
          controller: _description,
          minLines: 4,
          maxLines: 10,
          maxLength: 2000,
          textCapitalization: TextCapitalization.sentences,
          onChanged: changed,
          decoration: field(
            'What it does',
            hint: 'What you offer, who it is for, and anything members should know.',
            error: _descriptionError,
          ),
        ),
        const SizedBox(height: Gap.lg),
        Text('How members reach you', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: Gap.xs),
        Text(
          'At least one of phone, email or website.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: Gap.md),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          onChanged: changed,
          decoration: field('Phone', error: _contactError),
        ),
        const SizedBox(height: Gap.md),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          onChanged: changed,
          decoration: field('Email', error: _emailError),
        ),
        const SizedBox(height: Gap.md),
        TextField(
          controller: _website,
          keyboardType: TextInputType.url,
          autocorrect: false,
          onChanged: changed,
          decoration: field('Website', hint: 'example.com', error: _linkError(_website)),
        ),
        const SizedBox(height: Gap.md),
        TextField(
          controller: _other,
          keyboardType: TextInputType.url,
          autocorrect: false,
          onChanged: changed,
          decoration: field(
            'Other link (optional)',
            hint: 'Instagram, Facebook or a booking page',
            error: _linkError(_other),
          ),
        ),
        const SizedBox(height: Gap.xl),
        _PicturePicker(
          label: 'Logo',
          help: 'A square picture works best.',
          path: _logoPath,
          url: pending?.logoUrl ?? existing?.logoUrl,
          square: true,
          onPick: () => _pick(logo: true),
        ),
        const SizedBox(height: Gap.lg),
        _PicturePicker(
          label: 'Cover picture',
          help: 'Shown across the top of your page. A wide photo of your shop, team or work.',
          path: _bannerPath,
          url: pending?.bannerUrl ?? existing?.bannerUrl,
          square: false,
          onPick: () => _pick(logo: false),
        ),
        const SizedBox(height: Gap.xl),
        FormError(_error),
        BusyButton(label: _buttonLabel, busy: _busy, onPressed: _send),
      ],
    );
  }
}

/// A picture slot: what is there now (a new pick, or the one already saved), and a button to choose one.
class _PicturePicker extends StatelessWidget {
  const _PicturePicker({
    required this.label,
    required this.help,
    required this.square,
    required this.onPick,
    this.path,
    this.url,
  });

  final String label;
  final String help;
  final bool square;
  final VoidCallback onPick;
  final String? path;
  final String? url;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final saved = (url ?? '').isEmpty ? null : url;
    final has = path != null || saved != null;
    final preview = path != null
        ? Image.file(File(path!), fit: BoxFit.cover)
        : saved != null
        ? CachedNetworkImage(
            imageUrl: saved,
            fit: BoxFit.cover,
            errorWidget: (_, _, _) => const ColoredBox(color: AppColors.muted),
          )
        : const ColoredBox(
            color: AppColors.muted,
            child: Icon(Icons.image_outlined, color: AppColors.mutedForeground),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label (optional)', style: theme.textTheme.titleSmall),
        const SizedBox(height: Gap.xs),
        Text(help, style: theme.textTheme.bodySmall),
        const SizedBox(height: Gap.sm),
        Row(
          children: [
            Container(
              width: square ? 72 : 144,
              height: 72,
              decoration: BoxDecoration(border: Border.all(color: AppColors.border)),
              child: preview,
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Semantics(
                button: true,
                label: '${has ? 'Change' : 'Choose'} ${label.toLowerCase()}',
                onTap: onPick,
                excludeSemantics: true,
                child: OutlinedButton(onPressed: onPick, child: Text(has ? 'Change' : 'Choose')),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
