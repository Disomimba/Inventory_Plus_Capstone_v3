import 'package:flutter_test/flutter_test.dart';
import 'package:inventory_plus/services/store_access_service.dart';

StoreAccessSettings settingsFor(StoreDayHours wednesday) => StoreAccessSettings(
  locationId: 'test-store',
  openingTime: '08:00:00',
  closingTime: '17:00:00',
  staffAccessBeforeMinutes: 0,
  staffAccessAfterMinutes: 0,
  restrictStaffLogin: true,
  allowAdminAnytime: true,
  weeklyHours: {3: wednesday},
);

void main() {
  test('rejects a closing time almost a day after opening', () {
    final settings = settingsFor(
      const StoreDayHours(openingTime: '08:00:00', closingTime: '07:55:00'),
    );
    expect(settings.firstInvalidHoursDay, 3);
  });

  test('keeps a normal overnight shift valid', () {
    final settings = settingsFor(
      const StoreDayHours(openingTime: '20:00:00', closingTime: '10:00:00'),
    );
    expect(settings.firstInvalidHoursDay, isNull);
  });

  test('rejects zero-length hours', () {
    final settings = settingsFor(
      const StoreDayHours(openingTime: '08:00:00', closingTime: '08:00:00'),
    );
    expect(settings.firstInvalidHoursDay, 3);
  });
}
