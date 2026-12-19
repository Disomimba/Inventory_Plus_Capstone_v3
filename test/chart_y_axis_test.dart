import 'package:flutter_test/flutter_test.dart';
import 'package:inventory_plus/ui/widgets/chart_y_axis.dart';

void main() {
  test('scale rounds the top up to a whole step', () {
    final scale = ChartAxisScale.forMax(143.45);
    expect(scale.max, 150);
    expect(scale.ticks, [0, 50, 100, 150]);
  });

  test('scale with exact maximum keeps it as the top tick', () {
    final scale = ChartAxisScale.forMax(100);
    expect(scale.max, 100);
    expect(scale.ticks, [0, 25, 50, 75, 100]);
  });

  test('whole-number scale never uses fractional steps', () {
    expect(ChartAxisScale.forMax(2, wholeNumbers: true).ticks, [0, 1, 2]);
    expect(ChartAxisScale.forMax(7, wholeNumbers: true).ticks, [0, 2, 4, 6, 8]);
  });

  test('empty data shows only a 0 line', () {
    final scale = ChartAxisScale.forMax(0);
    expect(scale.ticks, [0]);
    expect(scale.max, 1);
  });

  test('yFor maps 0 to the bottom and the top tick to the inset', () {
    final scale = ChartAxisScale.forMax(100);
    expect(scale.yFor(0, 112, topInset: 30), 112);
    expect(scale.yFor(100, 112, topInset: 30), 30);
    expect(scale.yFor(50, 112, topInset: 30), 71);
  });

  test('axis labels are compact', () {
    expect(chartAxisMoney(0), '₱0');
    expect(chartAxisMoney(250), '₱250');
    expect(chartAxisMoney(1500), '₱1.5k');
    expect(chartAxisMoney(12500), '₱12.5k');
    expect(chartAxisMoney(2000000), '₱2M');
    expect(chartAxisNumber(8), '8');
  });
}
