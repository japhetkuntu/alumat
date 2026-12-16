import 'dart:async';

import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The forms on screen that would lose something if they were left now.
final unsavedWorkProvider = Provider<UnsavedWork>((ref) => UnsavedWork());

class UnsavedWork {
  final _checks = <bool Function()>{};

  bool get any => _checks.any((dirty) => dirty());

  /// True if there is nothing to lose, or the member says they don't mind losing it.
  Future<bool> okToLeave(BuildContext context) async => !any || await confirmDiscard(context);
}

Future<bool> confirmDiscard(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard your changes?'),
        content: const Text("What you've entered here hasn't been saved."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.destructive),
            child: const Text('Discard'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
        ],
      ),
    ) ??
    false;

/// Asks before a form is left with something in it that hasn't been saved: by the back button,
/// Android's back gesture, or (through [unsavedWorkProvider]) a tap on the tab bar.
///
/// A form counts as changed when any of [controllers] no longer holds what it started with, or
/// [alsoChanged] is true (a chosen photo, say). The form's own `pop` after saving is not stopped.
class DiscardGuard extends ConsumerStatefulWidget {
  const DiscardGuard({
    required this.controllers,
    required this.child,
    this.alsoChanged = false,
    super.key,
  });

  final List<TextEditingController> controllers;
  final bool alsoChanged;
  final Widget child;

  @override
  ConsumerState<DiscardGuard> createState() => _DiscardGuardState();
}

class _DiscardGuardState extends ConsumerState<DiscardGuard> {
  late final List<String> _start;
  late final UnsavedWork _work = ref.read(unsavedWorkProvider);
  bool _shownDirty = false;

  bool _dirty() {
    if (widget.alsoChanged) return true;
    for (var i = 0; i < _start.length; i++) {
      if (widget.controllers[i].text.trim() != _start[i].trim()) return true;
    }
    return false;
  }

  void _onEdit() {
    if (_dirty() != _shownDirty) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _start = [for (final c in widget.controllers) c.text];
    for (final c in widget.controllers) {
      c.addListener(_onEdit);
    }
    _work._checks.add(_dirty);
  }

  @override
  void dispose() {
    _work._checks.remove(_dirty);
    for (final c in widget.controllers) {
      c.removeListener(_onEdit);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _shownDirty = _dirty();
    return PopScope<Object?>(
      canPop: !_shownDirty,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        final navigator = Navigator.of(context);
        unawaited(
          confirmDiscard(context).then((leave) {
            if (leave && mounted) navigator.pop();
          }),
        );
      },
      child: widget.child,
    );
  }
}
