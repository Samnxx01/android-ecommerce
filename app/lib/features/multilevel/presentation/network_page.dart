import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../domain/network.dart';
import 'network_view_model.dart';
import 'link_form.dart';
import 'sales_panel.dart';

class NetworkPage extends StatelessWidget {
  const NetworkPage({super.key,required this.area, required this.view,required this.back,required this.validate});
  final NetworkArea area;
  final String view;
  final VoidCallback back;
  final Future<bool> Function() validate;
  @override
  Widget build(BuildContext context)=>ChangeNotifierProvider(
    create:(ctx)=>NetworkViewModel(ctx.read<NetworkRepository>(),area,view,validate)..refresh(),
    child:Consumer<NetworkViewModel>(builder:(context,m,_)=>Scaffold(
      appBar:AppBar(leading:BackButton(onPressed:back),title:Text(area.title),actions:[
        IconButton(tooltip:'Actualizar',onPressed:m.busy?null:m.refresh,icon:const Icon(Icons.refresh))
      ]),
      body:SafeArea(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:820),
        child:ListView(padding:const EdgeInsets.all(16),children:[
          if(m.busy)const LinearProgressIndicator(),
          if(m.error!=null)Text(m.error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
          if(area==NetworkArea.salesLinks||area==NetworkArea.invites) LinkForm(m,key:const ValueKey('link')),
          if(area==NetworkArea.sales)...[
            SegmentedButton<bool>(showSelectedIcon:false,segments:const[
              ButtonSegment(value:false,label:Text('Productos')),
              ButtonSegment(value:true,label:Text('Atribución')),
            ],selected:{m.viewingReport},onSelectionChanged:m.busy?null:(s)=>m.toggleReport(s.first)),
            const SizedBox(height:16),
            if(!m.viewingReport)SalesPanel(m,key:const ValueKey('sales'))
            else ...[
              DropdownButtonFormField<String>(initialValue:m.status,
                decoration:const InputDecoration(labelText:'Estado de comisión'),
                items:const[
                  DropdownMenuItem(value:'all',child:Text('Todos')),
                  DropdownMenuItem(value:'procesada',child:Text('Procesada')),
                  DropdownMenuItem(value:'pendiente',child:Text('Pendiente')),
                ],onChanged:m.busy?null:(v)=>m.filter(state:v)),
              if(m.report case final report?)...[
                _Totals(report.totals),
                ..._receipts(report.receipts),
                if(report.pages>1) Row(mainAxisAlignment:MainAxisAlignment.center, children:[
                  IconButton(tooltip:'Anterior',onPressed:m.busy||m.page==1?null:()=>m.filter(next:m.page-1),icon:const Icon(Icons.chevron_left)),
                  Text('${m.page} de ${report.pages}'),
                  IconButton(tooltip:'Siguiente',onPressed:m.busy||m.page>=report.pages?null:()=>m.filter(next:m.page+1),icon:const Icon(Icons.chevron_right)),
                ])
              ]
            ],
          ],
          if(m.commissions case final board?)...[
            _Totals(board.totals),
            Text('Comisiones por referido',style:Theme.of(context).textTheme.titleMedium),
            ..._receipts(board.receipts)
          ],
          if(m.roots case final roots?)...[
            Text('Red de ${roots.fold<int>(0,(n,r)=>n+r.size)} personas',style:Theme.of(context).textTheme.titleLarge),
            if(roots.isEmpty)const Text('Aún no hay referidos.'),
            for(final root in roots)_Branch(root,0)
          ]
        ]))),
      ))));
}

List<Widget> _receipts(List<Commission> items)=>[
  if(items.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('Sin comisiones en esta consulta.')),
  for(final r in items)Card(child:ListTile(title:Text(r.label),subtitle:Text([r.detail,'${r.amount} · ${r.state}'].where((s)=>s.isNotEmpty).join('\n'))))
];

class _Branch extends StatelessWidget {
  const _Branch(this.node,this.depth);
  final Referral node;
  final int depth;
  @override
  Widget build(BuildContext context)=>Padding(
    padding:EdgeInsets.only(left:depth>0&&depth<5?10:0),
    child:ExpansionTile(
      tilePadding:EdgeInsets.zero,
      title:Text(node.name),
      subtitle:Text('${node.detail}\n${node.children.length} directos · ${node.vouchers.length} comisiones'),
      children:[
        if(node.vouchers.isNotEmpty)..._receipts(node.vouchers),
        if(node.vouchers.isEmpty&&node.children.isEmpty)const Text('Sin movimientos ni referidos directos.'),
        for(final child in node.children)_Branch(child,depth+1),
      ],
    ),
  );
}

class _Totals extends StatelessWidget {
  const _Totals(this.data);
  final Map<String,String> data;
  @override
  Widget build(BuildContext context)=>Card(color:Theme.of(context).colorScheme.secondaryContainer,
    child:Padding(padding:const EdgeInsets.all(16),child:Column(children:[
      for(final e in data.entries)if(e.value.isNotEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:4),
        child:Row(children:[Expanded(child:Text(e.key)),Flexible(child:Text(e.value,style:Theme.of(context).textTheme.titleMedium))]))
    ])));
}
