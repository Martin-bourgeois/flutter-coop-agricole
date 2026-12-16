import '../state/coop_state.dart';

Future<void> seedDemoData(CoopState state) async {
  final suffix = (DateTime.now().microsecondsSinceEpoch % 100000000).toString().padLeft(8, '0');
  final awa = await state.addProducer(
    name: 'Awa Dossou',
    village: 'Djougou',
    phone: '+22901$suffix',
    identityChecked: true,
  );
  final kossi = await state.addProducer(
    name: 'Kossi Kpédji',
    village: 'Natitingou',
    phone: '+22902$suffix',
    identityChecked: true,
  );

  await state.addCollection(
    producerId: awa.id,
    product: 'Soja',
    quantityKg: 65,
    unitPrice: 300,
  );
  await state.addCollection(
    producerId: kossi.id,
    product: 'Maïs',
    quantityKg: 125.5,
    unitPrice: 175,
  );
}
