import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_value_layout.dart';

void main() {
  test('templateFromValue keeps separators', () {
    expect(templateFromValue('84 250,17 €'), '## ###,## €');
  });

  test('end alignment pads the start', () {
    final cells = alignCells(
      template: '## ###,##',
      value: '1 200,00',
      align: ValueCellAlign.end,
    );
    expect(cells.length, 9);
    expect(cells.first.hidden, '#');
    expect(cells.first.isSlot, isTrue);
    expect(cells.first.revealed, isNull);
    expect(cells[1].revealed, '1');
    expect(cells[2].hidden, ' ');
    expect(cells.last.revealed, '0');
  });

  test('start alignment pads the end', () {
    final cells = alignCells(
      template: '################',
      value: 'kettle-otter-19',
      align: ValueCellAlign.start,
    );
    expect(cells.length, 16);
    expect(cells.first.revealed, 'k');
    expect(cells.last.revealed, isNull);
  });

  test('value longer than template', () {
    final cells = alignCells(
      template: '###',
      value: '12345',
      align: ValueCellAlign.end,
    );
    expect(cells.length, 5);
    expect(cells.take(2).map((c) => c.hidden), [null, null]);
    expect(cells.where((c) => c.hidden != null).length, 3);
    expect(cells.map((c) => c.revealed).join(), '12345');
  });

  test('empty inputs', () {
    expect(
      alignCells(template: '', value: '', align: ValueCellAlign.start),
      isEmpty,
    );
    expect(
      alignCells(
        template: '##',
        value: '',
        align: ValueCellAlign.end,
      ).every((c) => c.revealed == null),
      isTrue,
    );
  });

  test('graphemes count as one cell', () {
    final cells = alignCells(
      template: templateFromValue('5 €'),
      value: '5 €',
      align: ValueCellAlign.start,
    );
    expect(cells.length, 3);
    expect(cells.last.revealed, '€');
  });
}
