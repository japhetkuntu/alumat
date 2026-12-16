import 'dart:io';

import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/discard_guard.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:alumunion_app/features/profile/data/profile_repository.dart';
import 'package:alumunion_app/features/profile/domain/profile_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

class EditProfileScreen extends ConsumerWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Reached from the profile screen, which has already loaded it.
    final profile = ref.watch(myProfileProvider).value;
    if (profile == null) return Scaffold(appBar: AppBar());
    return _EditForm(profile: profile);
  }
}

class _EditForm extends ConsumerStatefulWidget {
  const _EditForm({required this.profile});

  final MemberProfile profile;

  @override
  ConsumerState<_EditForm> createState() => _EditFormState();
}

class _EditFormState extends ConsumerState<_EditForm> {
  late final _phone = TextEditingController(text: widget.profile.phone);
  late final _jobTitle = TextEditingController(text: widget.profile.jobTitle);
  late final _company = TextEditingController(text: widget.profile.company);
  late final _location = TextEditingController(text: widget.profile.location);
  late final _linkedIn = TextEditingController(text: widget.profile.linkedInUrl);
  late final _bio = TextEditingController(text: widget.profile.bio);
  late bool _showEmail = widget.profile.showEmailOnDirectory;
  late bool _showPhone = widget.profile.showPhoneOnDirectory;
  late bool _showCompany = widget.profile.showCompanyOnDirectory;
  late bool _showBio = widget.profile.showBioOnDirectory;
  late bool _introductions = widget.profile.allowIntroductions;
  String? _photoPath;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_phone, _jobTitle, _company, _location, _linkedIn, _bio]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 85,
    );
    if (picked != null) setState(() => _photoPath = picked.path);
  }

  Future<void> _choosePhoto() async {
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
    if (source != null) await _pickPhoto(source);
  }

  /// Fields are sent only when changed. The API keeps a field it isn't sent.
  String? _changed(TextEditingController c, String? before) {
    final now = c.text.trim();
    return now == (before ?? '').trim() ? null : now;
  }

  Future<void> _save() async {
    final linkedIn = _linkedIn.text.trim();
    if (linkedIn.isNotEmpty && !linkedIn.startsWith('http')) {
      setState(() => _error = 'Paste the full LinkedIn address, starting with https://');
      return;
    }
    final p = widget.profile;
    final changes = ProfileChanges(
      phone: _changed(_phone, p.phone),
      jobTitle: _changed(_jobTitle, p.jobTitle),
      company: _changed(_company, p.company),
      location: _changed(_location, p.location),
      linkedInUrl: _changed(_linkedIn, p.linkedInUrl),
      bio: _changed(_bio, p.bio),
      showEmailOnDirectory: _showEmail == p.showEmailOnDirectory ? null : _showEmail,
      showPhoneOnDirectory: _showPhone == p.showPhoneOnDirectory ? null : _showPhone,
      showCompanyOnDirectory: _showCompany == p.showCompanyOnDirectory ? null : _showCompany,
      showBioOnDirectory: _showBio == p.showBioOnDirectory ? null : _showBio,
      allowIntroductions: _introductions == p.allowIntroductions ? null : _introductions,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(profileRepositoryProvider).update(changes, photoPath: _photoPath);
      ref.invalidate(myProfileProvider);
      confirmHaptic();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile saved')));
        context.pop();
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = ApiException.messageFor(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = widget.profile;
    Widget field(
      TextEditingController c,
      String label, {
      TextInputType? keyboard,
      int maxLines = 1,
      String? hint,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: Gap.lg),
      child: TextField(
        controller: c,
        keyboardType: keyboard,
        maxLines: maxLines,
        minLines: maxLines > 1 ? 3 : 1,
        textCapitalization: keyboard == null
            ? TextCapitalization.sentences
            : TextCapitalization.none,
        decoration: InputDecoration(labelText: label, hintText: hint, alignLabelWithHint: true),
      ),
    );

    return DiscardGuard(
      controllers: [_phone, _jobTitle, _company, _location, _linkedIn, _bio],
      alsoChanged: _photoPath != null,
      child: Scaffold(
        appBar: AppBar(title: const Text('Edit profile')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
            children: [
              Row(
                children: [
                  ClipOval(
                    child: SizedBox.square(
                      dimension: 72,
                      child: _photoPath != null
                          ? Image.file(File(_photoPath!), fit: BoxFit.cover)
                          : PersonAvatar(name: p.fullName, photoUrl: p.profilePictureUrl, size: 72),
                    ),
                  ),
                  const SizedBox(width: Gap.lg),
                  OutlinedButton(
                    onPressed: _choosePhoto,
                    // The theme makes buttons full width; in a row this one sizes to its label.
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                    child: const Text('Change photo'),
                  ),
                ],
              ),
              const SizedBox(height: Gap.xl),
              Text('${p.fullName}  ·  ${p.email}', style: theme.textTheme.bodySmall),
              const SizedBox(height: Gap.xl),
              field(_phone, 'Phone', keyboard: TextInputType.phone),
              field(_jobTitle, 'Job title'),
              field(_company, 'Company or organisation'),
              field(_location, 'City or town'),
              field(
                _linkedIn,
                'LinkedIn',
                keyboard: TextInputType.url,
                hint: 'https://linkedin.com/in/…',
              ),
              field(_bio, 'About you', maxLines: 6),
              const SizedBox(height: Gap.sm),
              const SectionHeader(
                'In the directory',
                subtitle: 'What other members can see. Your name and photo always show.',
              ),
              PanelList(
                children: [
                  SwitchListTile.adaptive(
                    title: const Text('Email'),
                    value: _showEmail,
                    onChanged: (v) => setState(() => _showEmail = v),
                  ),
                  SwitchListTile.adaptive(
                    title: const Text('Phone'),
                    value: _showPhone,
                    onChanged: (v) => setState(() => _showPhone = v),
                  ),
                  SwitchListTile.adaptive(
                    title: const Text('Work'),
                    value: _showCompany,
                    onChanged: (v) => setState(() => _showCompany = v),
                  ),
                  SwitchListTile.adaptive(
                    title: const Text('About you'),
                    value: _showBio,
                    onChanged: (v) => setState(() => _showBio = v),
                  ),
                  SwitchListTile.adaptive(
                    title: const Text('Introductions'),
                    subtitle: const Text('Members may ask to be introduced to you'),
                    value: _introductions,
                    onChanged: (v) => setState(() => _introductions = v),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: Gap.lg),
                Text(_error!, style: const TextStyle(color: AppColors.destructive)),
              ],
              const SizedBox(height: Gap.xl),
              BusyButton(label: 'Save', busy: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
