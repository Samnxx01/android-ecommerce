import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../domain/network.dart';
import 'network_view_model.dart';

class LinkForm extends StatefulWidget {
  const LinkForm(this.model,{super.key});
  final NetworkViewModel model;
  @override
  State<LinkForm> createState()=>_LinkFormState();
}

class _LinkFormState extends State<LinkForm> {
  String email='', product='';
  bool catalog=false;
  void changed(VoidCallback edit)=>setState((){
    edit();
    widget.model.clearLink();
  });
  @override
  Widget build(BuildContext context){
    final m=widget.model;
    final invite=m.area==NetworkArea.invites;
    final products=m.board?.products??const <SalesProduct>[];
    final stale=product.isNotEmpty && !products.any((p)=>p.id==product);
    final link=m.link;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch, children:[
      Text(invite?'Invita a alguien a comprar una membresía.':'Elige dónde empezará la compra. El servidor asociará el enlace a tu cuenta.'),
      const SizedBox(height:16),
      if(!invite)...[
        DropdownButtonFormField<String>(
          key:ValueKey(stale),
          initialValue:stale?'':product,isExpanded:true,
          decoration:const InputDecoration(labelText:'Producto de origen'),
          items:[const DropdownMenuItem(value:'',child:Text('Venta general')),
            for(final p in products)DropdownMenuItem(value:p.id,child:Text(p.name,overflow:TextOverflow.ellipsis))],
          onChanged:m.busy?null:(v)=>changed((){product=v??'';catalog=product.isNotEmpty;}),
        ),
        if(stale)const Text('El producto ya no está disponible. Vuelve a elegir.'),
        const SizedBox(height:12),
        SegmentedButton<bool>(segments:const [
          ButtonSegment(value:false,label:Text('Inicio')),
          ButtonSegment(value:true,label:Text('Productos')),
        ],selected:{catalog},onSelectionChanged:m.busy?null:(s)=>changed(()=>catalog=s.first)),
        const SizedBox(height:16),
      ],
      TextField(enabled:!m.busy,keyboardType:TextInputType.emailAddress,
        decoration:const InputDecoration(labelText:'Correo del cliente (opcional)'),
        onChanged:(v)=>changed(()=>email=v.trim())),
      const SizedBox(height:16),
      FilledButton.icon(onPressed:m.busy||stale?null:()=>m.generate(LinkRequest(invite:invite,email:email,product:product,catalog:catalog)),icon:const Icon(Icons.link),label:const Text('Generar enlace')),
      if(link!=null)...[
        const SizedBox(height:16),
        SelectableText(link.url.toString()),
        if(link.attribution.isNotEmpty)Text('Atribución · ${link.attribution}'),
        OutlinedButton.icon(onPressed:()async{
          await Clipboard.setData(ClipboardData(text:link.url.toString()));
          if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Enlace copiado')));
        },icon:const Icon(Icons.copy),label:const Text('Copiar enlace')),
      ],
    ]);
  }
}
