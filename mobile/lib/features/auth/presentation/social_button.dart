import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/widgets/pressable.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/auth/data/social_auth.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// "Continue with Apple" or "Continue with Google": shows the provider's sheet, then hands the
/// chosen account to [onPicked], staying busy until that finishes. Only build it for a provider
/// in [socialProvidersProvider].
class SocialButton extends ConsumerStatefulWidget {
  const SocialButton({
    required this.provider,
    required this.label,
    required this.onPicked,
    super.key,
  });

  final SocialProvider provider;
  final String label;
  final Future<void> Function(SocialCredential credential) onPicked;

  @override
  ConsumerState<SocialButton> createState() => _SocialButtonState();
}

class _SocialButtonState extends ConsumerState<SocialButton> {
  bool _busy = false;

  Future<void> _press() async {
    final auth = ref.read(switch (widget.provider) {
      SocialProvider.apple => appleAuthProvider,
      SocialProvider.google => googleAuthProvider,
    });
    if (auth == null || _busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final credential = await auth.pickAccount();
      if (credential != null && mounted) await widget.onPicked(credential);
    } on Object catch (e, stack) {
      debugPrint('${widget.provider.label} sign-in: $e\n$stack');
      final message = e is ApiException || e is DioException
          ? ApiException.messageFor(e, stack)
          : "${widget.provider.label} sign-in didn't work just now. Try again, or use your email.";
      messenger.showSnackBar(SnackBar(content: ToastContent(message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final apple = widget.provider == SocialProvider.apple;
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (_busy)
          SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: apple ? Colors.white : null),
          )
        else if (apple)
          const Icon(Icons.apple, size: 24)
        else
          SvgPicture.string(_googleMark, width: 20, height: 20),
        const SizedBox(width: 10),
        Flexible(child: Text(widget.label, textAlign: TextAlign.center)),
      ],
    );
    final onPressed = _busy ? null : _press;
    return Pressable(
      // Apple asks for its button in black or white; Google's is white.
      child: apple
          ? FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.black,
                foregroundColor: Colors.white,
              ),
              onPressed: onPressed,
              child: child,
            )
          : OutlinedButton(onPressed: onPressed, child: child),
    );
  }
}

/// Google's "G", as its sign-in branding guidelines require it on the button.
// ignore_for_file: missing_whitespace_between_adjacent_strings
const _googleMark =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">'
    '<path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/>'
    '<path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/>'
    '<path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/>'
    '<path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/>'
    '</svg>';
