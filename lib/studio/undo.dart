import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'studio.dart';

/// One change Alex made, and how to take it back.
class UndoStep {
  UndoStep(this.label, this.undo, this.redo);
  final String label;
  final Future<void> Function() undo, redo;
}

/// Ctrl+Z / Ctrl+Y over Alex's own edits, for as long as the app is open.
/// Only what the client has not seen is recorded: publishing, quotes, bills, replies and
/// server-side deletes are not undoable.
class UndoStack extends ChangeNotifier {
  static final instance = UndoStack();
  static const max = 500;
  final _done = <UndoStep>[], _undone = <UndoStep>[];

  bool get canUndo => _done.isNotEmpty;
  bool get canRedo => _undone.isNotEmpty;
  String? get nextUndo => canUndo ? _done.last.label : null;
  String? get nextRedo => canRedo ? _undone.last.label : null;

  void push(UndoStep step) {
    _done.add(step);
    if (_done.length > max) _done.removeAt(0);
    _undone.clear();
    notifyListeners();
  }

  /// The label of what was undone; null when there was nothing. A failed write stays on its stack.
  Future<String?> undo() => _move(_done, _undone, (s) => s.undo());
  Future<String?> redo() => _move(_undone, _done, (s) => s.redo());

  Future<String?> _move(List<UndoStep> from, List<UndoStep> to, Future<void> Function(UndoStep) run) async {
    if (from.isEmpty) return null;
    final step = from.removeLast();
    try {
      await run(step);
    } catch (_) {
      from.add(step);
      rethrow;
    } finally {
      notifyListeners();
    }
    to.add(step);
    return step.label;
  }

  @visibleForTesting
  void clear() {
    _done.clear();
    _undone.clear();
  }
}

/// The values [after] replaces in [doc], to write back on undo (a missing field is removed again).
Map<String, dynamic> valuesBefore(Map<String, dynamic>? doc, Map<String, dynamic> after) => {
      for (final k in after.keys)
        k: k == 'updatedAt'
            ? FieldValue.serverTimestamp()
            : (doc != null && doc.containsKey(k) ? doc[k] : FieldValue.delete()),
    };

/// Updates [doc] and records it, so Ctrl+Z puts the old values back.
Future<void> edit(String label, Doc doc, Map<String, dynamic> after) async {
  final before = valuesBefore(doc.data(), after);
  await doc.reference.update(after);
  UndoStack.instance.push(UndoStep(label, () => doc.reference.update(before), () => doc.reference.update(after)));
}

/// Deletes [doc] and records it: undo writes it back under the same id.
Future<void> deleteUndoable(String label, Doc doc) async {
  final data = doc.data()!;
  await doc.reference.delete();
  UndoStack.instance.push(UndoStep(label, () => doc.reference.set(data), doc.reference.delete));
}
