import 'package:flutter/material.dart';
import 'device.dart';
import 'model.dart';
import 'screens.dart';
import 'settings.dart';

class UpdatesPage extends StatefulWidget {
  final Model model;
  const UpdatesPage({super.key, required this.model});
  @override State<UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends State<UpdatesPage> {
  late final TextEditingController repo;
  Model get m => widget.model;
  bool preparing = false;
  @override void initState() {
    super.initState(); repo = TextEditingController(text: m.updates.repository);
  }
  @override void dispose() { repo.dispose(); super.dispose(); }

  Future<void> install() async {
    if (preparing || m.updates.busy || m.locked) return;
    setState(() => preparing = true);
    try {
      await m.updates.install(() async {
        if (!mounted || m.locked) throw const FormatException('Odblokuj aplikację i ponów instalację.');
        String? password = await vault.read(key:'auto_backup_password');
        if (password == null) {
          if (!mounted || m.locked) throw const FormatException('Odblokuj aplikację i ponów instalację.');
          password = await askSecret(context, 'Szyfrowana kopia przed aktualizacją', 'Hasło kopii',
              twice: true, hint: 'Minimum 12 znaków. Zachowaj hasło poza telefonem.');
          if (password == null) throw const FormatException('Anulowano aktualizację.');
        }
        if (password.runes.length < 12) throw const FormatException('Hasło kopii jest zbyt krótkie.');
        if (!mounted || m.locked) throw const FormatException('Odblokuj aplikację i ponów instalację.');
        await m.backupBeforeUpdate(password);
        if (!mounted || m.locked) throw const FormatException('Odblokuj aplikację i ponów instalację.');
      });
    } catch (e) {
      if (mounted) message(context, e is FormatException ? e.message : 'Nie udało się przygotować instalacji.');
    } finally { if (mounted) setState(() => preparing = false); }
  }
  @override Widget build(BuildContext context) => AnimatedBuilder(animation:m.updates,builder:(c,_) {
    final u=m.updates, r=u.release, disabled=u.busy||preparing;
    if (!u.supported) return Scaffold(appBar:AppBar(title:const Text('Aktualizacje iOS')),body:ListView(padding:const EdgeInsets.all(20),children:[
      Text('Personal Assistant ${u.version}',style:Theme.of(c).textTheme.titleLarge),
      const SizedBox(height:12),
      const Text('W wersji instalowanej przez AltStore Classic podpis odnawia AltStore, a nie sam Personal Assistant.'),
      const SizedBox(height:12),
      const Text('Zostaw AltServer włączony na Windowsie. Połącz iPhone i PC z tą samą siecią Wi-Fi lub przez USB. AltStore próbuje odnowić ważność automatycznie. Sprawdzaj dni ważności w My Apps.'),
      const SizedBox(height:12),
      const Text('Jeżeli automatyczne odnowienie się nie powiedzie, użyj Refresh All w AltStore. Aktualizacje kodu instaluj z nowego IPA podpisanego tym samym kontem. Nie odinstalowuj aplikacji bez kopii danych.'),
      const SizedBox(height:12),
      const Text('Wersja webowa PWA nie wymaga odnawiania podpisu.'),
    ]));
    return Scaffold(appBar:AppBar(title:const Text('Aktualizacje')),body:ListView(padding:const EdgeInsets.all(18),children:[
      Card(child:Padding(padding:const EdgeInsets.all(18),child:Row(children:[
        Icon(u.available?Icons.system_update:Icons.verified_outlined,size:40,color:Theme.of(c).colorScheme.primary),
        const SizedBox(width:16),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Zainstalowana wersja ${u.version}',style:Theme.of(c).textTheme.titleLarge),
          Text('Kompilacja ${u.installedCode}'),const SizedBox(height:8),Text(u.status),
          if(u.lastCheck!=null)Text('Ostatnia próba: ${MaterialLocalizations.of(c).formatShortDate(u.lastCheck!.toLocal())} ${TimeOfDay.fromDateTime(u.lastCheck!.toLocal()).format(c)}',style:Theme.of(c).textTheme.bodySmall),
        ]))]))),
      if(u.checking||u.installing||preparing)const LinearProgressIndicator(),
      if(r!=null)Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Wersja ${r.version}',style:Theme.of(c).textTheme.titleLarge),
        Text('${(r.bytes/1024/1024).toStringAsFixed(1)} MB • kompilacja ${r.code}'),
        const SizedBox(height:12),Text(r.notes.isEmpty?'Brak opisu zmian.':r.notes),
        if(u.downloading)...[const SizedBox(height:14),LinearProgressIndicator(value:u.progress),Text('${(u.progress*100).floor()}%'),OutlinedButton(onPressed:u.cancel,child:const Text('Anuluj pobieranie'))],
        if(!u.downloading&&u.available)...[
          const SizedBox(height:12),
          SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:disabled?null:(u.ready?install:u.download),icon:Icon(u.ready?Icons.system_update:Icons.download),label:Text(u.ready?'Instaluj aktualizację':'Pobierz aktualizację'))),
          if(!u.ready)OutlinedButton(onPressed:disabled?null:u.skip,child:const Text('Pomiń tę wersję')),
        ],
        if(!u.available)TextButton(onPressed:disabled?null:u.showSkipped,child:const Text('Pokaż pominiętą wersję')),
        if(u.ready&&!u.installing)TextButton(onPressed:disabled?null:u.download,child:const Text('Pobierz ponownie')),
      ]))),
      const SizedBox(height:8),
      OutlinedButton.icon(onPressed:disabled||u.repository.isEmpty?null:()=>u.check(manual:true,notify:m.notifications),icon:const Icon(Icons.refresh),label:const Text('Sprawdź teraz')),
      Card(child:SwitchListTile(value:u.automatic,onChanged:disabled?null:(v)=>u.setting('update_automatic',v),title:const Text('Automatyczne sprawdzanie'),subtitle:const Text('Raz na dobę przy uruchomieniu, odblokowaniu lub powrocie do aplikacji.'))),
      Card(child:SwitchListTile(value:u.wifiOnly,onChanged:disabled?null:(v)=>u.setting('update_wifi',v),title:const Text('Pobieranie tylko przez Wi-Fi'),subtitle:const Text('Zatrzymuje pobieranie po wykryciu utraty Wi-Fi.'))),
      Card(child:SwitchListTile(value:u.backup,onChanged:disabled?null:(v)=>u.setting('update_backup',v),title:const Text('Kopia przed aktualizacją'),subtitle:const Text('Szyfrowana lokalna kopia danych. Nie zawiera loginów.'))),
      const SizedBox(height:14),
      Text('Źródło aktualizacji',style:Theme.of(c).textTheme.titleMedium),
      const SizedBox(height:6),
      TextField(controller:repo,enabled:!disabled,autocorrect:false,decoration:const InputDecoration(labelText:'Publiczne repozytorium GitHub',hintText:'właściciel/repozytorium')),
      const SizedBox(height:8),
      OutlinedButton(onPressed:disabled?null:() async{
        await safe(c,() async {await u.configure(repo.text);if(u.repository.isNotEmpty)await u.check(manual:true,notify:m.notifications);});
      },child:const Text('Zapisz źródło i sprawdź')),
      const Text('Źródło ustawiasz raz. Musi zawierać stabilne wydanie z podpisanym APK. Nie są wysyłane dane asystenta. Android wymaga potwierdzenia aktualizacji i zgodnego klucza podpisu. Nie odinstalowuj starszej wersji w celu aktualizacji.'),
    ]));
  });
}
