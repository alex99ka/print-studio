import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:print_studio/studio/undo.dart';
import 'package:print_studio/ui/undo_controls.dart';

void main() {
  final stack = UndoStack.instance;
  late List<String> log;
  UndoStep step(String name) => UndoStep(name, () async => log.add('undo $name'), () async => log.add('redo $name'));

  setUp(() {
    stack.clear();
    log = [];
  });

  test('undo and redo walk the stack; a new change drops what was undone', () async {
    stack
      ..push(step('a'))
      ..push(step('b'));
    expect(await stack.undo(), 'b');
    expect(await stack.undo(), 'a');
    expect(await stack.undo(), isNull);
    expect(await stack.redo(), 'a');
    stack.push(step('c'));
    expect(stack.canRedo, isFalse);
    expect(log, ['undo b', 'undo a', 'redo a']);
  });

  test('keeps the newest ${UndoStack.max} steps', () async {
    for (var i = 0; i <= UndoStack.max; i++) {
      stack.push(step('$i'));
    }
    var n = 0;
    while (await stack.undo() != null) {
      n++;
    }
    expect(n, UndoStack.max);
    expect(log.last, 'undo 1'); // step 0 fell off
  });

  test('a failed undo stays on the stack to try again', () async {
    stack.push(UndoStep('x', () async => throw StateError('offline'), () async {}));
    await expectLater(stack.undo(), throwsStateError);
    expect(stack.nextUndo, 'x');
  });

  test('undo writes back the old values, and removes fields that were missing', () {
    final before = valuesBefore({'notes': 'old'}, {'notes': 'new', 'gift': 'mug', 'updatedAt': 1});
    expect(before['notes'], 'old');
    expect(before['gift'], FieldValue.delete());
    expect(before['updatedAt'], FieldValue.serverTimestamp());
  });

  testWidgets('Ctrl+Z undoes, Ctrl+Y redoes, but inside a text field it is the text undo', (tester) async {
    stack.push(step('a'));
    final field = FocusNode();
    await tester.pumpWidget(MaterialApp(
        home: UndoKeys(child: Scaffold(body: Column(children: [TextField(focusNode: field), const UndoButtons(color: Colors.black)])))));
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pumpAndSettle();
    expect(log, ['undo a']);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyY);
    await tester.pumpAndSettle();
    expect(log, ['undo a', 'redo a']);

    field.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pumpAndSettle();
    expect(log, ['undo a', 'redo a']);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  });
}
