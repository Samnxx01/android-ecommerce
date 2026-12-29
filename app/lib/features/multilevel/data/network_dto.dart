import '../domain/network.dart';

Map asObject(Object? value) {
  if(value is! Map)throw NetworkFailure.invalid;
  return value;
}
List<Map> objects(Object? value){
  if(value is! List)throw NetworkFailure.invalid;
  return value.map(asObject).toList();
}
String stringOf(Object? value)=>value is String||value is num?value.toString().trim():'';
num number(Object? value){
  final n=num.tryParse(stringOf(value));
  if(n==null||!n.isFinite)throw NetworkFailure.invalid;
  return n;
}

List<SalesProduct> readProducts(dynamic raw){
  final list=raw is Map?raw['data']??raw['productos']:raw;
  final ids=<String>{};
  final result=<SalesProduct>[];
  for(final row in objects(list)){
    final id=stringOf(row['iud']??row['_id']);
    final name=stringOf(row['nombreProducto']??row['nombre']??row['name']);
    if(id.isNotEmpty&&name.isNotEmpty&&ids.add(id)){
      result.add((id:id,name:name,levels:const <Rate>[],active:false));
    }
  }
  return result;
}

List<SalesProduct> withLevels(List<SalesProduct> products,dynamic response){
  final lookup={for(final row in objects(asObject(response)['data']))if(row['originType']=='producto')stringOf(row['originId']):row};
  return products.map((p){
    final data=lookup[p.id];
    return (id:p.id,name:p.name,active:data!=null&&data['estado']!=false,levels:<Rate>[
      for(final row in objects(data?['levels']??[]))
        (generation:number(row['gen']).toInt(),percent:number(row['percent']))
    ]);
  }).toList();
}

String describe(List<Object?> values)=>values.map(stringOf).where((s)=>s.isNotEmpty).join(' · ');

SalesReport readReport(dynamic raw){
  final data=asObject(asObject(raw)['data']);
  final kpi=asObject(data['kpi']);
  final flow=asObject(data['funnel']);
  final codes=asObject(flow['atribuciones']);
  return (
    totals:{
      'Atribuciones':stringOf(codes['total']),
      'Activas':stringOf(codes['active']),
      'Resueltas':stringOf(codes['resolved']),
      'Vencidas':stringOf(codes['expired']),
      'Carritos con enlace':stringOf(flow['carritosEnlace']),
      'Ventas confirmadas':stringOf(flow['ventasConfirmadas']),
      'Base de ventas':stringOf(kpi['montoBaseTotal']),
      'Comisiones':stringOf(kpi['montoComisionTotal']),
      'Pendientes':stringOf(kpi['comisionesPendientes']),
    },
    pages:number(asObject(data['paginacion'])['totalPages']).toInt(),
    receipts:<Commission>[for(final r in objects(data['registros']))(
      label:stringOf(r['referenciaPersonalizada']??r['ventaReferenciaId']??r['id']),
      detail:describe([r['fecha'],r['origenComision'],if(r['attributionId']!=null)'Atribución ${r['attributionId']}',if(r['sponsor'] is Map)r['sponsor']['correo'],r['motivoEstado']]),
      amount:number(r['montoComisionTotal']),state:stringOf(r['estado'])
    )]);
}

Commission voucher(Map row,String label)=>(
  label:label,
  detail:describe([row['fecha'],row['motivo'],if(row['porcentaje']!=null)'${row['porcentaje']} %']),
  amount:number(row['montoGanado']??0),state:stringOf(row['status'])
);

List<Referral> readTree(dynamic raw){
  Referral node(Map current){
    final person=asObject(current['usuario']);
    final name=[person['nombre'],person['apellido']].map(stringOf).join(' ').trim();
    return Referral(name.isEmpty?stringOf(person['correo']??person['id']):name,
      describe(['Nivel ${current['nivel']}', if(name.isNotEmpty)person['correo']]),
      objects(current['referidos']??[]).map(node).toList(),
      vouchers:[for(final r in objects(current['vouchersHistoricos']??[]))voucher(r,'Comisión')]);
  }
  return objects(asObject(asObject(raw)['data'])['arbol']).map(node).toList();
}

ReferralBoard readCommissions(dynamic raw){
  final users=objects(asObject(raw)['usuarios']);
  num sum(String key)=>users.fold<num>(0,(value,user)=>value+number(user[key]??0));
  return ReferralBoard({
    'Saldo actual':sum('saldoActual').toString(),
    'Pendiente':sum('totalPendiente').toString(),
    'Pagado':sum('totalPagado').toString(),
    'Cuentas':users.length.toString(),
  },[for(final user in users)for(final item in objects(user['vouchers']??[]))
    voucher(item,describe([user['nombre']??user['correo'],item['referidoNombre']??item['referidoCorreo'],if(item['ciclo']!=null)'Ciclo ${item['ciclo']}']))]);
}
