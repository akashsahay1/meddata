import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/presentation/screens/auth/auth_widgets.dart';

void main() {
  test('passwords need 8 characters, like the server', () {
    expect(AuthValidators.password(''), isNotNull);
    expect(AuthValidators.password('rajesh7'), 'At least 8 characters');
    expect(AuthValidators.password('rajesh78'), isNull);
  });

  test('a mobile number is needed, 10 digits like the server', () {
    expect(AuthValidators.phone(''), 'Enter your mobile number');
    expect(AuthValidators.phone('  '), 'Enter your mobile number');
    expect(AuthValidators.phone('12345'), 'Enter a 10-digit mobile number');
    expect(AuthValidators.phone('5876543210'), 'Enter a 10-digit mobile number');
    expect(AuthValidators.phone('9876543210'), isNull);
    expect(AuthValidators.phone('+91 98765-43210'), isNull);
    expect(AuthValidators.phone('09876543210'), isNull);
  });
}
