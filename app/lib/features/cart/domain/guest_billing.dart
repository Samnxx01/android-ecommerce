typedef Location = ({String id, String name});
typedef BillingDepartment = ({Location location, List<Location> cities});
typedef BillingCatalog = ({
  List<BillingDocument> documents,
  List<BillingDepartment> departments,
});

class BillingDocument {
  const BillingDocument(
    this.code,
    this.name, {
    this.min = 1,
    this.max = 30,
    this.numeric = false,
    this.description = '',
  });

  final String code, name, description;
  final int min, max;
  final bool numeric;

  bool get company =>
      code == '31' || '$code $name'.toUpperCase().contains('NIT');

  String? validate(String value) {
    final pattern = numeric ? RegExp(r'^\d+$') : RegExp(r'^[A-Za-z0-9]+$');
    if (value.length < min || value.length > max || !pattern.hasMatch(value)) {
      if (description.isNotEmpty) {
        return 'El documento debe tener $description.';
      }
      return 'Usa de $min a $max ${numeric ? "dígitos" : "letras o números"}.';
    }
    return null;
  }
}

class GuestBilling {
  const GuestBilling({
    required this.documentType,
    required this.number,
    required this.name,
    required this.email,
    required this.phone,
    required this.address,
    required this.department,
    required this.city,
    this.company = false,
    this.checkDigit = '',
    this.customerId = '',
    this.alternate = false,
  });

  final String documentType, number, name, checkDigit, customerId;
  final String email, phone, address;
  final Location department, city;
  final bool company, alternate;
}

typedef BillingChallenge = ({bool required, String maskedEmail});
typedef BillingIdentity = ({GuestBilling data, bool locked});

abstract interface class GuestBillingRepository {
  Future<BillingCatalog> catalog();
  Future<BillingIdentity?> account();
  Future<BillingChallenge> lookup(String number);
  Future<String> sendCode(String number);
  Future<BillingIdentity> verify(String number, String code);
}
