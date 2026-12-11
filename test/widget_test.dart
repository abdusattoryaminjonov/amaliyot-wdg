import 'package:amaliyot_wdg/api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('countOf: total, items, ro\'yxat va summary', () {
    expect(AmaliyotApi.countOf({'items': [], 'total': 42}), 42);
    expect(AmaliyotApi.countOf({'items': [1, 2, 3]}), 3);
    expect(AmaliyotApi.countOf([1, 2]), 2);
    expect(AmaliyotApi.countOf({'count': 7}), 7);
    expect(AmaliyotApi.countOf('x'), isNull);
  });

  test('nameOf', () {
    expect(AmaliyotApi.nameOf({'name': 'Pedagogik amaliyot'}), 'Pedagogik amaliyot');
    expect(AmaliyotApi.nameOf({'id': 5}), '#5');
  });
}
