import 'package:material_ui/material_ui.dart';
import '../domain/network.dart';
import 'network_view_model.dart';

class SalesPanel extends StatefulWidget {
  const SalesPanel(this.model,{super.key});
  final NetworkViewModel model;
  @override
  State<SalesPanel> createState()=>_SalesPanelState();
}
class _SalesPanelState extends State<SalesPanel> {
  String filter='';
  @override
  Widget build(BuildContext context){
    final m=widget.model;
    final board=m.board;
    if(board==null)return const SizedBox.shrink();
    final matches=board.products.where((p)=>p.name.toLowerCase().contains(filter)).toList();
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('Comisiones por producto',style:Theme.of(context).textTheme.titleLarge),
      Padding(padding:const EdgeInsets.symmetric(vertical:14),
        child:Text('${board.configured} de ${board.products.length} productos con niveles activos')),
      TextField(decoration:const InputDecoration(labelText:'Buscar producto',prefixIcon:Icon(Icons.search)),onChanged:(v)=>setState(()=>filter=v.trim().toLowerCase())),
      if(matches.isEmpty)const Text('Sin productos para mostrar.'),
      for(final p in matches) Card(child:ExpansionTile(key:PageStorageKey(p.id), title:Text(p.name),
        subtitle:Text(p.levels.isEmpty?'Sin configurar':p.active?'${p.levels.length} niveles':'Inactivo'),
        children:[
          for(final r in p.levels)ListTile(title:Text('Generación ${r.generation}'),trailing:Text('${r.percent} %')),
          if(board.canEdit)TextButton.icon(onPressed:m.busy?null:() async {
            final result=await showDialog<List<Rate>>(context:context,builder:(_)=>_RateEditor(p));
            if(result!=null && context.mounted)await m.updateRates(p,result);
          },icon:const Icon(Icons.edit_outlined),label:const Text('Configurar niveles')),
        ])),
    ]);
  }
}

class _RateEditor extends StatefulWidget {
  const _RateEditor(this.product);
  final SalesProduct product;
  @override
  State<_RateEditor> createState()=>_RateEditorState();
}
class _RateEditorState extends State<_RateEditor> {
  late final rows=[for(final level in widget.product.levels)_RateInput(level.generation,level.percent),if(widget.product.levels.isEmpty)_RateInput(1,0)];
  String? error;
  @override
  Widget build(BuildContext context)=>AlertDialog(
    title:Text(widget.product.name),
    scrollable:true,
    content:Column(mainAxisSize:MainAxisSize.min, children:[
      const Text('Guardar activa esta distribución de comisiones.'),
      for(final row in rows)Row(key:ObjectKey(row),children:[
        Expanded(child:TextFormField(initialValue:row.gen,decoration:const InputDecoration(labelText:'Nivel'),keyboardType:TextInputType.number,onChanged:(v)=>row.gen=v)),
        const SizedBox(width:6),
        Expanded(child:TextFormField(initialValue:row.rate,decoration:const InputDecoration(labelText:'%'),keyboardType:const TextInputType.numberWithOptions(decimal:true),onChanged:(v)=>row.rate=v)),
        IconButton(onPressed:rows.length==1?null:()=>setState(()=>rows.remove(row)),tooltip:'Quitar nivel',icon:const Icon(Icons.remove_circle_outline))
      ]),
      TextButton(onPressed:()=>setState(()=>rows.add(_RateInput((int.tryParse(rows.last.gen)??rows.length)+1,0))),child:const Text('Agregar nivel')),
      if(error!=null) Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error))
    ]),
    actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancelar')),
      FilledButton(onPressed:(){
        final levels=[for(final row in rows)(generation:int.tryParse(row.gen)??0,percent:num.tryParse(row.rate.replaceAll(',','.'))??-1)];
        try{SaveCommissionRates.validate(levels);Navigator.pop(context,levels);}
        on FormatException catch(e){setState(()=>error=e.message);}
      },child:const Text('Guardar y activar'))]);
}
class _RateInput {
  _RateInput(int id,num value):gen=id.toString(),rate=value.toString();
  String gen,rate;
}
