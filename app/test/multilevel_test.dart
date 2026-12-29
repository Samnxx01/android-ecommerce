import 'dart:async';
import 'package:app/core/network/bearer_session.dart';
import 'package:app/core/network/socket_events.dart';
import 'package:app/features/governance/data/governance_repository.dart';
import 'package:app/features/menu/domain/native_route.dart';
import 'package:app/features/menu/domain/menu.dart';
import 'package:app/features/cart/data/cart_remote.dart';
import 'package:app/features/cart/domain/cart.dart';
import 'package:app/features/multilevel/domain/network.dart';
import 'package:app/features/multilevel/data/network_remote.dart';
import 'package:app/features/multilevel/data/network_dto.dart';
import 'package:app/features/multilevel/presentation/network_page.dart';
import 'package:app/features/multilevel/presentation/network_view_model.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

const base='/admin/multi-nivel/parametros-referidos';
const view='$base/dashboard-referidos';

void main(){
  late Dio dio;
  late List<RequestOptions> calls;
  late NetworkRemote remote;
  late StreamController<SocketInvalidation> events;
  late bool allow;
  late String pipeline;
  setUp((){
    calls=[];
    events=StreamController.broadcast(sync:true);
    allow=true;
    pipeline='venta';
    dio=Dio(BaseOptions(baseUrl:'https://example.org'));
    dio.interceptors.add(InterceptorsWrapper(onRequest:(r,h){
      calls.add(r);
      final value=switch(r.path){
        '/api/seguridad/rutas/mis-acciones'=>{'data':{'metodos':['GET',if(allow)'POST',if(allow)'PUT']}},
        '/api/referido/enlace/attribution'=>{'codigoReferido':'promo','attributionId':'attr','jwtReferido':'private'},
        '/api/referido/attribution/resolve/promo'=>{'data':{'pipeline':pipeline,'guestSessionId':'guest-1'}},
        '/api/carrito'=>{'data':{'items':[]}},
        '/api/productos/admin/ventas/listar'=>{'data':[{'iud':'p1','nombre':'Prueba'}]},
        '/api/comisiones-origen/'=>{'data':[{'originType':'producto','originId':'p1','levels':[{'gen':1,'percent':5}]}]},
        '/api/comisiones-origen/niveles'=>{'ok':true},
        '/api/membresia/seguridad/referidos/mi-red'=>{'data':{'arbol':[
          {'usuario':{'nombre':'Carmen'},'nivel':1,'referidos':[
            {'usuario':{'nombre':'Diana'},'nivel':2,'referidos':[],'vouchersHistoricos':[{'montoGanado':20,'status':'pagado'}]}
          ]}
        ]}},
        '/api/referido/listarSaldoRefere'=>{'usuarios':[
          {'saldoActual':10,'totalPagado':15,'totalPendiente':2,'nombre':'A','vouchers':[{'montoGanado':15,'status':'pagado'}]}
        ]},
        _=>throw StateError(r.path),
      };
      h.resolve(Response(requestOptions:r,data:value,statusCode:200));
    }));
    remote=NetworkRemote(GovernanceRemote(dio,BearerSession()),events:events.stream);
  });
  tearDown(()async{dio.close(force:true);await events.close();});

  test('La facturación de la red no abre DIAN. Respeta la rama y el dominio',(){
    ServicePage? page(String path,[String host='mabsbygabs.com'])=>NativeRoute.resolve(MenuItemRoute('',Uri.https(host,path),const [])).page;
    expect(page('$base/facturacion'),ServicePage.membershipBilling);
    expect(page('$base/facturacion/resultados-de-pagos'),ServicePage.membershipResults);
    expect(page('$base/portal-de-pago'),ServicePage.membershipPortal);
    expect(page(view),ServicePage.referrals);
    expect(page('$view/configuracion-arbol'),ServicePage.referralTree);
    expect(page('$base/generador-enlace'),ServicePage.referralLinks);
    expect(page('/admin/multi-nivel/parametros-ventas/generador-enlace'),ServicePage.salesLinks);
    expect(page('/admin/multi-nivel/parametros-ventas/dashboard-ventas'),ServicePage.salesNetwork);
    expect(page('/admin/facturacion'),ServicePage.dian);
    expect(page(view,'example.org'),isNull);
  });

  test('Atribución de producto y de membresía generan enlaces distintos sin credenciales',()async{
    final sale=await remote.generate(view,const LinkRequest(invite:false,product:'p1',catalog:true));
    expect(sale.url.toString(),'https://mabsbygabs.com/productos?at=promo');
    expect(calls.last.headers['x-mabs-vista'],view);
    expect(calls.last.data,{'originType':'producto','originId':'p1','redirectTo':'productos','attributionSource':'generador_enlace_ventas'});
    final invite=await remote.generate(view,const LinkRequest(invite:true));
    expect(invite.url.toString(),'https://mabsbygabs.com/membresia/pago?at=promo');
    expect(calls.last.data,{'originType':'membresia','redirectTo':'referidos'});
    allow=false;
    await expectLater(remote.generate(view,const LinkRequest(invite:true)),throwsA(NetworkFailure.denied));
    expect(calls.where((r)=>r.method=='POST').length,2);
  });

  test('El enlace de venta no sustituye la sesión privada del carrito',() async {
    final cart=CartRemote(dio,null);
    const url='https://mabsbygabs.com/productos?at=promo';
    await expectLater(cart.applyLink('https://example.org/productos?at=promo'),throwsA(CartFailure.rejected));
    expect(calls,isEmpty);
    pipeline='referidos';
    await expectLater(cart.applyLink(url),throwsA(CartFailure.rejected));
    pipeline='venta';
    await cart.applyLink(url);
    await cart.fetch();
    expect(calls.last.headers['x-session-id'],cart.sessionId);
    expect(calls.last.headers['x-guest-session-id'],'guest-1');
    cart.clearLink();
    await cart.fetch();
    expect(calls.last.headers.containsKey('x-guest-session-id'),isFalse);
  });

  test('Niveles únicos, ordenados y autorizados antes de guardar',()async{
    final board=await remote.sales(view);
    expect(board.configured,1);
    final save=SaveCommissionRates(remote);
    final p=board.products.single;
    await expectLater(save(view,p,[(generation:1,percent:3),(generation:1,percent:3)]),throwsFormatException);
    await save(view,p,[(generation:2,percent:3),(generation:1,percent:5)]);
    expect(calls.last.data['levels'].first['gen'],1);
    allow=false;
    await expectLater(save(view,p,[(generation:1,percent:5)]),throwsA(NetworkFailure.denied));
    expect(calls.where((r)=>r.method=='PUT').length,1);
  });
  test('La venta conserva la atribución, el estado y las métricas de conversión',(){
    final report=readReport({'data':{'kpi':{'montoComisionTotal':10},'funnel':{'atribuciones':{'total':5},'ventasConfirmadas':2},'registros':[{'id':'s','attributionId':'abc','montoComisionTotal':10,'estado':'procesada'}],'paginacion':{'totalPages':2}}});
    expect(report.receipts.single.detail,contains('abc'));
    expect(report.totals['Ventas confirmadas'],'2');
    expect(report.pages,2);
  });
  testWidgets('El árbol conserva sus niveles y los recibos del referido',(tester)async{
    await tester.pumpWidget(Provider<NetworkRepository>.value(value:remote,child:MaterialApp(home:NetworkPage(area:NetworkArea.tree,view:view,back:(){},validate:()async=>true))));
    await tester.pumpAndSettle();
    expect(find.text('Diana'),findsNothing);
    await tester.tap(find.text('Carmen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Diana'));
    await tester.pumpAndSettle();
    expect(find.textContaining('pagado'),findsOneWidget);
  });
  testWidgets('Las notificaciones de comisión se agrupan y se libera la suscripción',(tester)async{
    final model=NetworkViewModel(remote,NetworkArea.referrals,view,()async=>true);
    for(var i=0;i<3;i++){events.add(const SocketInvalidation('comisiones:invalidado'));}
    await tester.pump(const Duration(milliseconds:500));
    expect(calls.length,1);
    expect(model.commissions?.totals['Saldo actual'],'10');
    model.dispose();
    expect(events.hasListener,isFalse);
  });
}