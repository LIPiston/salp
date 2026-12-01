import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

Widget _terminalApp(Terminal terminal, ScrollController controller) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 480,
          height: 240,
          child: TerminalView(
            terminal,
            scrollController: controller,
            autofocus: false,
            hardwareKeyboardOnly: true,
          ),
        ),
      ),
    ),
  );
}

void _writeLines(Terminal terminal, int count) {
  final buffer = StringBuffer();
  for (var i = 0; i < count; i++) {
    buffer.writeln('scrollback line $i 0123456789abcdef');
  }
  terminal.write(buffer.toString());
}

void main() {
  testWidgets('scrolling a terminal updates hit testing without throwing', (
    tester,
  ) async {
    final terminal = Terminal(maxLines: 1000);
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_terminalApp(terminal, controller));
    _writeLines(terminal, 200);
    await tester.pump();
    await tester.pump();

    final state = tester.state<TerminalViewState>(find.byType(TerminalView));
    final dynamic render = state.renderTerminal;
    final position = controller.position;
    expect(position.maxScrollExtent, greaterThan(0));
    expect(position.pixels, position.maxScrollExtent);

    final before = render.getCellOffset(Offset.zero) as CellOffset;
    controller.jumpTo(position.maxScrollExtent / 2);
    final after = render.getCellOffset(Offset.zero) as CellOffset;
    expect(after.y, lessThan(before.y));

    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('scroll to bottom stays pinned across output and resize', (
    tester,
  ) async {
    final terminal = Terminal(maxLines: 1000);
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_terminalApp(terminal, controller));
    _writeLines(terminal, 200);
    await tester.pump();
    await tester.pump();

    var position = controller.position;
    expect(position.pixels, position.maxScrollExtent);

    // Scrolling away from the bottom disables the follow behaviour.
    controller.jumpTo(0);
    await tester.pump();
    _writeLines(terminal, 20);
    await tester.pump();
    await tester.pump();
    expect(controller.position.pixels, 0);

    // Returning to the bottom re-enables it for both new output and resizes.
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    _writeLines(terminal, 20);
    await tester.pump();
    await tester.pump();
    position = controller.position;
    expect(position.pixels, position.maxScrollExtent);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 480,
              height: 320,
              child: TerminalView(
                terminal,
                scrollController: controller,
                autofocus: false,
                hardwareKeyboardOnly: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    position = controller.position;
    expect(position.pixels, position.maxScrollExtent);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
