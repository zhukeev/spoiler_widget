import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

void main() {
  group('SpoilerValueController', () {
    test('starts hidden and reveals once', () {
      final controller = SpoilerValueController();
      addTearDown(controller.dispose);
      var notifications = 0;
      controller.addListener(() => notifications++);

      expect(controller.isHidden, isTrue);
      controller.reveal();
      expect(controller.isHidden, isFalse);
      expect(notifications, 1);
      controller.reveal();
      expect(notifications, 1);
    });

    test('toggle flips and hide notifies', () {
      final controller = SpoilerValueController(hidden: false);
      addTearDown(controller.dispose);
      var notifications = 0;
      controller.addListener(() => notifications++);

      controller.toggle();
      expect(controller.isHidden, isTrue);
      controller.hide();
      expect(notifications, 1);
      controller.toggle();
      expect(controller.isHidden, isFalse);
      expect(notifications, 2);
    });
  });

  group('DecryptEffect.charsetFor', () {
    test('digits for a numeric value', () {
      expect(const DecryptEffect().charsetFor('482 913'), '0123456789');
    });

    test('letters and digits otherwise', () {
      final charset = const DecryptEffect().charsetFor('kettle-otter-19');
      expect(charset, contains('k'));
      expect(charset, contains('9'));
    });

    test('explicit charset wins', () {
      expect(const DecryptEffect(charset: 'ab').charsetFor('123'), 'ab');
    });
  });

  test('effects compare by value and align', () {
    expect(const OdometerEffect(), const OdometerEffect());
    expect(
      const OdometerEffect(stagger: Duration(milliseconds: 1)),
      isNot(const OdometerEffect()),
    );
    expect(const DecryptEffect(), const DecryptEffect());
    expect(const OdometerEffect().align, ValueCellAlign.end);
    expect(const DecryptEffect().align, ValueCellAlign.start);
  });
}
