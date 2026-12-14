import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/errors.dart';
import '../studio/undo.dart';

Future<void> _run(BuildContext context, {required bool redo}) async {
  final messenger = ScaffoldMessenger.of(context);
  final stack = UndoStack.instance;
  try {
    final label = await (redo ? stack.redo() : stack.undo());
    if (label == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('${redo ? 'בוצע שוב' : 'בוטל'}: $label'), duration: const Duration(seconds: 2)));
  } catch (e) {
    showError(messenger, e, redo ? 'הביצוע מחדש נכשל' : 'הביטול נכשל');
  }
}

class _UndoIntent extends Intent {
  const _UndoIntent({required this.redo});
  final bool redo;
}

class _UndoAction extends ContextAction<_UndoIntent> {
  // Inside a text field Ctrl+Z is the field's own text undo: stay out of its way.
  @override
  bool isEnabled(_UndoIntent intent, [BuildContext? context]) =>
      FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() == null;

  @override
  void invoke(_UndoIntent intent, [BuildContext? context]) {
    if (context != null) _run(context, redo: intent.redo);
  }
}

/// Ctrl+Z undoes, Ctrl+Y or Ctrl+Shift+Z redoes, anywhere under [child].
class UndoKeys extends StatelessWidget {
  const UndoKeys({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Shortcuts(
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.keyZ, control: true): _UndoIntent(redo: false),
          SingleActivator(LogicalKeyboardKey.keyY, control: true): _UndoIntent(redo: true),
          SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true): _UndoIntent(redo: true),
        },
        child: Actions(
          actions: {_UndoIntent: _UndoAction()},
          // Something must hold focus for the keys to arrive before Alex clicks anything.
          child: Focus(autofocus: true, child: child),
        ),
      );
}

/// ↶ ↷ in the top bar (the phone has no keyboard), with what each would take back.
class UndoButtons extends StatelessWidget {
  const UndoButtons({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: UndoStack.instance,
        builder: (context, _) {
          final s = UndoStack.instance;
          return Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: s.canUndo ? 'ביטול: ${s.nextUndo} (Ctrl+Z)' : 'אין מה לבטל',
              color: color,
              disabledColor: color.withValues(alpha: 0.35),
              icon: const Icon(Icons.undo),
              onPressed: s.canUndo ? () => _run(context, redo: false) : null,
            ),
            IconButton(
              tooltip: s.canRedo ? 'ביצוע שוב: ${s.nextRedo} (Ctrl+Y)' : 'אין מה לבצע שוב',
              color: color,
              disabledColor: color.withValues(alpha: 0.35),
              icon: const Icon(Icons.redo),
              onPressed: s.canRedo ? () => _run(context, redo: true) : null,
            ),
          ]);
        },
      );
}
