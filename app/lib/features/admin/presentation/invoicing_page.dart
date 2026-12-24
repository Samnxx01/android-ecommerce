import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../domain/invoicing.dart';
import 'invoicing_view_model.dart';

class InvoicingPage extends StatelessWidget {
  const InvoicingPage({super.key,required this.view,required this.resource,
    required this.back,required this.validate});
  final String view;
  final SalesResource resource;
  final VoidCallback back;
  final Future<bool> Function() validate;

  @override
  Widget build(BuildContext context)=>ChangeNotifierProvider(
    create:(c)=>InvoicingViewModel(c.read<InvoicingRepository>(),resource,view,validate)..load(),
    child:_SalesBody(back),
  );
}

class _SalesBody extends StatelessWidget {
  const _SalesBody(this.back);
  final VoidCallback back;

  Future<void> confirm(BuildContext context,InvoicingViewModel model,SalesRecord row)async{
    if(!model.allowed(row))return;
    final action=model.orders?'Emitir factura':'Transmitir a la DIAN';
    final environment=model.data!.environment;
    final accepted=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(action),
      content:SingleChildScrollView(child:Text([
        '${model.orders?'Pedido':'Factura'} ${row.number}',
        row.customer, row.total,
        if(environment.isNotEmpty)'Entorno DIAN · $environment',
        if(model.orders)'Se usará la información fiscal del pedido aprobado. La transmisión puede ser automática según la configuración del servidor.'
        else 'Se solicitará el envío de esta factura electrónica a la DIAN. Consulta su estado después del envío.',
      ].where((s)=>s.isNotEmpty).join('\n\n'))),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(action)),
      ],
    ));
    if(context.mounted && accepted==true)await model.submit(row);
  }

  @override
  Widget build(BuildContext context) {
    final vm=context.watch<InvoicingViewModel>();
    final data=vm.data;
    return Scaffold(
      appBar:AppBar(leading:BackButton(onPressed:back),title:Text(vm.orders?'Pedidos aprobados':'Transmisión DIAN'),actions:[
        IconButton(tooltip:'Actualizar',onPressed:vm.busy?null:()=>vm.load(),icon:const Icon(Icons.refresh)),
      ]),
      body:SafeArea(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:760),child:Column(
        crossAxisAlignment:CrossAxisAlignment.stretch,
        children:[
          Padding(padding:const EdgeInsets.all(16),child:TextField(
            enabled:!vm.busy, textInputAction:TextInputAction.search,
            decoration:InputDecoration(prefixIcon:const Icon(Icons.search),labelText:vm.orders?'Buscar pedidos':'Buscar facturas'),
            onSubmitted:(value)=>vm.load(search:value),
          )),
          if(vm.busy) const LinearProgressIndicator(),
          if(vm.notice!=null || vm.error!=null) Padding(padding:const EdgeInsets.all(12),child:Semantics(liveRegion:true,
            child:Text([?vm.notice,?vm.error].join('\n')))),
          if(data!=null)...[
            Padding(padding:const EdgeInsets.symmetric(horizontal:18,vertical:6),child:Text([
              if(data.environment.isNotEmpty)'DIAN · ${data.environment}',
              if(!data.canSubmit)'Solo lectura',
              if(data.total!=null)'${data.total} resultados',
            ].join(' · '))),
            if(data.rows.isEmpty) const Expanded(child:Center(child:Text('Sin resultados.'))) else
            Expanded(child:ListView.builder(padding:const EdgeInsets.symmetric(horizontal:12),
              itemCount:data.rows.length,itemBuilder:(ctx,i){
                final row=data.rows[i];
                return Card.filled(child:Padding(padding:const EdgeInsets.all(16),child:Column(
                  spacing:6,crossAxisAlignment:CrossAxisAlignment.start,
                  children:[
                    Text(row.number,style:Theme.of(ctx).textTheme.titleMedium),
                    if(row.customer.isNotEmpty)Text(row.customer),
                    if(row.total.isNotEmpty)Text(row.total),
                    if(row.status.isNotEmpty)Text(row.status),
                    if(row.cufe.isNotEmpty)SelectableText('CUFE · ${row.cufe}'),
                    if(vm.orders && row.invoiced)const Text('Factura generada'),
                    if(vm.allowed(row))Align(alignment:Alignment.centerRight,child:FilledButton.tonalIcon(
                      icon:Icon(vm.orders?Icons.receipt_long_outlined:Icons.send_outlined),
                      onPressed:()=>confirm(ctx,vm,row),label:Text(vm.orders?'Emitir factura':'Transmitir a la DIAN'),
                    )),
                  ],
                )));
              })),
            if(vm.orders && data.total!=null && (vm.page>1 || data.total!>data.rows.length))
            Row(mainAxisAlignment:MainAxisAlignment.center,children:[
              IconButton(tooltip:'Anterior',onPressed:vm.page<=1||vm.busy?null:()=>vm.load(next:vm.page-1),icon:const Icon(Icons.chevron_left)),
              Text('Página ${vm.page}'),
              IconButton(tooltip:'Siguiente',onPressed:vm.page*20>=data.total!||vm.busy?null:()=>vm.load(next:vm.page+1),icon:const Icon(Icons.chevron_right)),
            ]),
          ],
        ],
      )))),
    );
  }
}
