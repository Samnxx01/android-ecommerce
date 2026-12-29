import 'dart:async';
import 'package:flutter/foundation.dart';
import '../domain/network.dart';

class NetworkViewModel extends ChangeNotifier {
  NetworkViewModel(this.repository,this.area,this.view,this.validate) {
    _subscription=repository.changes(area).listen((_)=>schedule());
  }
  final NetworkRepository repository;
  final NetworkArea area;
  final String view;
  final Future<bool> Function() validate;
  late final StreamSubscription<void> _subscription;
  Timer? _timer;
  bool busy=false, _disposed=false, _pending=false;
  String? error;
  SalesBoard? board;
  ReferralBoard? commissions;
  List<Referral>? roots;
  NetworkLink? link;
  SalesReport? report;
  int page=1;
  String status='all';
  bool viewingReport=false;
  Future<void> filter({int next=1,String? state})=>run(()async{
    page=next;
    status=state??status;
    report=null;
    await load();
  });
  Future<void> toggleReport(bool show)=>run(()async{
    viewingReport=show;
    await load();
  });
  bool get alive => !_disposed;

  void schedule(){
    _pending=true;
    _timer?.cancel();
    if(!_disposed && !busy){
      _timer=Timer(const Duration(milliseconds:400),()=>unawaited(refresh()));
    }
  }

  Future<void> refresh()=>run(() async {
    _pending=false;
    await load();
  });

  Future<void> load() async {
    switch(area){
      case NetworkArea.sales:
        if(viewingReport){report=await repository.report(view,page,status);}
        else{board=await repository.sales(view);}
      case NetworkArea.salesLinks: board=SalesBoard(await repository.products(view),false);
      case NetworkArea.referrals: commissions=await repository.commissions(view);
      case NetworkArea.tree: roots=await repository.tree(view);
      default: break;
    }
  }

  void clearLink() {link=null;}
  void reset(){
    report=null;
    board=null;
    commissions=null;
    roots=null;
    link=null;
  }

  Future<void> run(Future<void> Function() action) async {
    if(_disposed || busy) return;
    busy=true;
    error=null;
    notifyListeners();
    try {
      await action();
    } catch(e){
      if(_disposed) return;
      if(e==NetworkFailure.expired || e==NetworkFailure.denied) reset();
      error=switch(e){
        FormatException() => e.message,
        NetworkFailure.expired => 'Verifica tu sesión antes de continuar.',
        NetworkFailure.denied => 'No tienes permiso para esta operación.',
        NetworkFailure.invalid => 'No se pudieron validar los datos.',
        NetworkFailure.conflict => 'La información cambió. Actualiza antes de continuar.',
        _ => 'No se pudo confirmar la operación. Actualiza para consultar el estado.',
      };
      if(e==NetworkFailure.expired) await validate();
    } finally {
      busy=false;
      if(!_disposed){
        notifyListeners();
        if(_pending) schedule();
      }
    }
  }

  Future<void> generate(LinkRequest request)=>run(() async {
    link=null;
    request.validate();
    link=await repository.generate(view,request);
  });

  Future<void> updateRates(SalesProduct product,List<Rate> rates)=>run(() async {
    if(board?.canEdit!=true) throw NetworkFailure.denied;
    await SaveCommissionRates(repository)(view,product,rates);
    if(alive) await load();
  });

  @override
  void dispose(){
    _disposed=true;
    _timer?.cancel();
    _subscription.cancel();
    super.dispose();
  }
}
