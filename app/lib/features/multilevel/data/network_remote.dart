import 'dart:async';

import '../../governance/data/governance_repository.dart';
import '../../governance/domain/governance.dart';
import '../../../core/network/socket_events.dart';
import '../domain/network.dart';
import 'network_dto.dart';

Future<T> networkCall<T>(Future<T> Function() task) async {
  try {return await task();}
  on GovernanceFailure catch(e) {
    throw switch(e){
      GovernanceFailure.unauthorized=>NetworkFailure.expired,
      GovernanceFailure.denied=>NetworkFailure.denied,
      GovernanceFailure.invalid=>NetworkFailure.invalid,
      GovernanceFailure.conflict=>NetworkFailure.conflict,
      _=>NetworkFailure.unavailable,
    };
  }
}

class NetworkRemote implements NetworkRepository {
  NetworkRemote(this.api,{this.events=const Stream.empty(),this.origin='https://mabsbygabs.com',this.invitePath='/membresia/pago'});
  final GovernanceRemote api;
  final Stream<SocketInvalidation> events;
  final String origin,invitePath;
  @override
  Stream<void> changes(NetworkArea area)=>events.where((e)=>e.event.isEmpty || (switch(area){
    NetworkArea.sales || NetworkArea.salesLinks=>e.event=='comisiones:invalidado'||e.event=='niveles-referido:invalidado'||e.event=='inventario:invalidado',
    NetworkArea.referrals || NetworkArea.tree=>e.event=='comisiones:invalidado'||e.event=='niveles-referido:invalidado',
    NetworkArea.invites=>false,
    _=>e.event=='membresia:invalidada'||e.event=='pagos-membresia:invalidado',
  })).map((_){});

  @override
  Future<SalesReport> report(String view,int page,String status)=>networkCall(()async=>readReport(await api.requestPath(view,'/api/comisiones-pipeline-b/dashboard',query:{'page':page,'limit':20,'estado':status})));

  @override
  Future<List<SalesProduct>> products(String view)=>networkCall(()async{
    final response=await api.requestPath(view,'/api/productos/admin/ventas/listar');
    return readProducts(response);
  });

  @override
  Future<SalesBoard> sales(String view)=>networkCall(()async{
    late final List<SalesProduct> catalog;
    late final dynamic config;
    late final Set<String> methods;
    try{(catalog,config,methods)=await (products(view),api.requestPath(view,'/api/comisiones-origen/'),api.methodsFor(view)).wait;}on ParallelWaitError catch(e){throw e.defaultError?.error??NetworkFailure.unavailable;}
    return SalesBoard(withLevels(catalog,config),methods.contains('PUT'));
  });

  @override
  Future<void> saveRates(String view,SalesProduct product,List<Rate> levels)=>networkCall(() async {
    if(!(await api.methodsFor(view)).contains('PUT'))throw NetworkFailure.denied;
    final latest=withLevels([product],await api.requestPath(view,'/api/comisiones-origen/')).single;
    if(latest.levels.length!=product.levels.length || latest.levels.indexed.any((entry)=>entry.$2!=product.levels[entry.$1])||latest.active!=product.active)throw NetworkFailure.conflict;
    await api.requestPath(view,'/api/comisiones-origen/niveles',method:'PUT',body:{
      'originType':'producto','originId':product.id,'estado':true,
      'levels':[for(final level in levels){'gen':level.generation,'percent':level.percent}]
    });
  });

  @override
  Future<NetworkLink> generate(String view,LinkRequest request)=>networkCall(()async{
    request.validate();
    if(!(await api.methodsFor(view)).contains('POST'))throw NetworkFailure.denied;
    final result=asObject(await api.requestPath(view,'/api/referido/enlace/attribution',method:'POST',body:{
      'originType':request.product.isEmpty?'membresia':'producto',
      if(request.product.isNotEmpty)'originId':request.product,
      if(request.email.isNotEmpty)'emailCliente':request.email,
      'redirectTo':request.destination,
      if(!request.invite)'attributionSource':'generador_enlace_ventas',
    }));
    final data=asObject(result['data']??result);
    final code=stringOf(data['codigoReferido']);
    final path=request.invite?invitePath:request.catalog?'/productos':'/public/render/home';
    final base=Uri.tryParse(origin);
    if(code.isEmpty||base==null||base.scheme!='https'||base.userInfo.isNotEmpty||base.host.isEmpty||!path.startsWith('/')||path.startsWith('//'))throw NetworkFailure.invalid;
    return (url:base.replace(path:path,queryParameters:{'at':code}), attribution:stringOf(data['attributionId']), product:request.product);
  }

  @override
  Future<ReferralBoard> commissions(String view)=>networkCall(()async=>readCommissions(await api.requestPath(view,'/api/referido/listarSaldoRefere')));

  @override
  Future<List<Referral>> tree(String view)=>networkCall(()async=>readTree(await api.requestPath(view,'/api/membresia/seguridad/referidos/mi-red')));
}
