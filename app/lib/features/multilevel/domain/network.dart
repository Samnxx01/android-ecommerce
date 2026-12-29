enum NetworkArea {
  sales('Dashboard de ventas'), salesLinks('Enlaces de venta'),
  referrals('Dashboard de referidos'), tree('Árbol de referidos'),
  invites('Enlaces de referidos'), portal('Portal de pago'),
  billing('Facturación de membresías'), results('Resultados de pagos');

  const NetworkArea(this.title);
  final String title;
}

enum NetworkFailure implements Exception { expired, denied, invalid, unavailable, conflict }

typedef Rate = ({int generation, num percent});
typedef SalesProduct = ({String id, String name, List<Rate> levels, bool active});

class SalesBoard {
  const SalesBoard(this.products, this.canEdit);
  final List<SalesProduct> products;
  final bool canEdit;
  int get configured => products.where((p) => p.levels.isNotEmpty && p.active).length;
}

class LinkRequest {
  const LinkRequest({required this.invite, this.email='', this.product='', this.catalog=false});
  final bool invite, catalog;
  final String email, product;
  String get destination => invite ? 'referidos' : catalog ? 'productos' : 'home';

  void validate() {
    if (invite && (catalog || product.isNotEmpty)) throw NetworkFailure.invalid;
    if (email.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)){
      throw const FormatException('Escribe un correo válido.');
    }
  }
}

typedef NetworkLink = ({Uri url, String attribution, String product});
typedef Commission = ({String label,String detail, num amount, String state});
class Referral {
  const Referral(this.name,this.detail,this.children,{this.vouchers=const []});
  final String name,detail;
  final List<Referral> children;
  final List<Commission> vouchers;
  int get size => 1 + children.fold<int>(0,(total,child) => total+child.size);
}

class ReferralBoard {
  const ReferralBoard(this.totals,this.receipts);
  final Map<String,String> totals;
  final List<Commission> receipts;
}

typedef SalesReport=({Map<String,String> totals,List<Commission> receipts,int pages});

abstract interface class NetworkRepository {
  Future<SalesReport> report(String view,int page,String status);
  Stream<void> changes(NetworkArea area);
  Future<SalesBoard> sales(String view);
  Future<void> saveRates(String view,SalesProduct product,List<Rate> levels);
  Future<List<SalesProduct>> products(String view);
  Future<NetworkLink> generate(String view,LinkRequest request);
  Future<ReferralBoard> commissions(String view);
  Future<List<Referral>> tree(String view);
}

class SaveCommissionRates {
  const SaveCommissionRates(this.repository);
  final NetworkRepository repository;
  Future<void> call(String view, SalesProduct product,List<Rate> levels) async {
    validate(levels);
    await repository.saveRates(view,product,levels.toList()..sort((a,b)=>a.generation.compareTo(b.generation)));
  }
  static void validate(List<Rate> levels){
    final generations=<int>{};
    num total=0;
    for (final r in levels) {
      if(r.generation<1 || !generations.add(r.generation) || !r.percent.isFinite || r.percent<0 || r.percent>100){
        throw const FormatException('Revisa las generaciones y porcentajes. No repitas niveles.');
      }
      total+=r.percent;
    }
    if(levels.isEmpty || total>100.0000001) throw const FormatException('Agrega niveles sin superar el 100 % en total.');
  }
}
