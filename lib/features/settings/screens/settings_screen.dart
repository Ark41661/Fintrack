import 'package:fintrack/core/providers/providers.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _pinSet = false;
  String _name = 'Pengguna';
  String? _savedSuccess;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final sec = ref.read(securityServiceProvider);
    final pin = await sec.isPinSet();
    final name = await ref.read(databaseProvider).getSetting('profile_name');
    if (mounted) setState((){ _pinSet=pin; _name=(name==null||name.isEmpty)? 'Pengguna': name; });
  }

  void _toast(String m){ setState(()=> _savedSuccess=m); Future.delayed(const Duration(seconds: 3), ()=> mounted? setState(()=> _savedSuccess=null):null); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
        Row(children: [const Icon(Icons.settings, size: 20, color: AppTheme.royalBlue), const SizedBox(width: 8), const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Pengaturan & Keamanan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)), Text('Kelola profil, PIN keamanan, dan kedaulatan data', style: TextStyle(fontSize: 11, color: AppTheme.textSlate500))]))]),
        const SizedBox(height: 14),
        if(_savedSuccess!=null) Container(margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: AppTheme.emeraldBg, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFA7F3D0))), child: Row(children: [const Icon(Icons.check_circle, size: 16, color: AppTheme.emerald), const SizedBox(width: 8), Expanded(child: Text(_savedSuccess!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.emeraldText)))])),
        _SectionCard(title: 'Profil', children: [
          ListTile(
            leading: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: AppTheme.royalBlueSoftBg, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.person_outline, color: AppTheme.royalBlue)),
            title: Text(_name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Nama pengguna'),
            trailing: const Icon(Icons.edit_outlined, size: 18),
            onTap: _editName,
          ),
        ]),
        const SizedBox(height: 12),
        _SectionCard(title: 'Keamanan', icon: Icons.lock_outline, children: [
          SwitchListTile(
            title: Text(_pinSet ? 'PIN 4 Digit Aktif' : 'Aktifkan PIN 4 Digit'),
            subtitle: const Text('Kunci aplikasi dengan PIN', style: TextStyle(fontSize: 11)),
            value: _pinSet,
            onChanged: (v) async {
              if (v) { await _setupPin(); } else { await ref.read(securityServiceProvider).removePin(); setState(()=>_pinSet=false); _toast('PIN dinonaktifkan'); }
            },
            activeColor: AppTheme.royalBlue,
          ),
          if (_pinSet) ListTile(leading: const Icon(Icons.key_outlined, size: 18), title: const Text('Ubah PIN'), onTap: _setupPin, trailing: const Icon(Icons.chevron_right, size: 18)),
        ]),
        const SizedBox(height: 12),
        _SectionCard(title: 'Kedaulatan & Cadangan Data', subtitle: '100% Offline / Lokal', icon: Icons.cloud_outlined, children: [
          _Tile(icon: Icons.download_rounded, color: AppTheme.royalBlue, bg: AppTheme.royalBlueSoftBg, title: 'Cadangkan Database (JSON)', subtitle: 'Download file backup lengkap', action: 'Download', onTap: _exportJson),
          _Tile(icon: Icons.upload_rounded, color: const Color(0xFF4F46E5), bg: const Color(0xFFE0E7FF), title: 'Pulihkan Data (Restore JSON)', subtitle: 'Import file backup sebelumnya', action: 'Pilih File', onTap: _importJson),
          _Tile(icon: Icons.table_chart_rounded, color: AppTheme.emerald, bg: AppTheme.emeraldBg, title: 'Ekspor Transaksi ke CSV', subtitle: 'Kompatibel Excel / Sheets', action: 'Unduh CSV', onTap: _exportCsv),
        ]),
        const SizedBox(height: 12),
        _SectionCard(title: 'Kelola Data', children: [
          ]),
          const SizedBox(height: 12),
        _SectionCard(title: 'Utilitas', children: [
          _Tile(icon: Icons.delete_forever, color: AppTheme.rose, bg: AppTheme.roseBg, title: 'Hapus Semua Data', subtitle: 'Kosongkan database', action: 'Hapus', onTap: _resetDatabase, danger: true),
        ]),
      ]),
    );
  }

  Widget _Tile({required IconData icon, required Color color, required Color bg, required String title, required String subtitle, required String action, required VoidCallback onTap, bool danger=false})=> ListTile(
    leading: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: color, size: 18)),
    title: Text(title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: danger?AppTheme.rose:null)),
    subtitle: Text(subtitle, style: const TextStyle(fontSize: 11)),
    trailing: Text(action, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
    onTap: onTap,
  );

  Future<void> _editName() async {
    final c = TextEditingController(text: _name);
    final ok = await showDialog<bool>(context: context, builder: (ctx)=> AlertDialog(title: const Text('Edit Nama Profil'), content: TextField(controller: c, decoration: const InputDecoration(labelText: 'Nama')), actions: [TextButton(onPressed: ()=>Navigator.pop(ctx,false), child: const Text('Batal')), FilledButton(onPressed: ()=>Navigator.pop(ctx,true), child: const Text('Simpan'))]));
    if (ok==true && c.text.trim().isNotEmpty){ await ref.read(databaseProvider).setSetting('profile_name', c.text.trim()); setState(()=>_name=c.text.trim()); ref.invalidate(profileNameProvider); _toast('Nama pengguna berhasil diperbarui'); }
  }

  Future<void> _exportJson() async { final p = await ref.read(exportImportServiceProvider).exportToFile(); await SharePlus.instance.share(ShareParams(files: [XFile(p)], text: 'FinTrack Backup')); _toast('Database berhasil diekspor ke file JSON'); }
  Future<void> _importJson() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
    if (res==null||res.files.single.path==null) return;
    final confirm = await showDialog<bool>(context: context, builder: (ctx)=> AlertDialog(title: const Text('Import Data'), content: const Text('Data saat ini akan diganti. Lanjutkan?'), actions: [TextButton(onPressed: ()=>Navigator.pop(ctx,false), child: const Text('Batal')), FilledButton(onPressed: ()=>Navigator.pop(ctx,true), child: const Text('Import'))]));
    if (confirm==true){ try{ await ref.read(exportImportServiceProvider).importFromFile(res.files.single.path!); invalidateFinancialData(ref); _toast('Data database berhasil dipulihkan!'); }catch(e){ if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: $e')));} }
  }
  Future<void> _exportCsv() async { final p = await ref.read(exportImportServiceProvider).exportTransactionsCsv(); await SharePlus.instance.share(ShareParams(files:[XFile(p)])); _toast('Laporan CSV berhasil diunduh'); }
  Future<void> _setupPin() async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx)=> AlertDialog(title: const Text('Atur PIN 4 Digit'), content: TextField(controller: c, decoration: const InputDecoration(labelText: 'PIN'), keyboardType: TextInputType.number, maxLength: 4, obscureText: true), actions: [TextButton(onPressed: ()=>Navigator.pop(ctx,false), child: const Text('Batal')), FilledButton(onPressed: ()=>Navigator.pop(ctx,true), child: const Text('Simpan'))]));
    if (ok==true && c.text.length==4){ await ref.read(securityServiceProvider).setPin(c.text); setState(()=>_pinSet=true); _toast('PIN Keamanan berhasil diubah'); }
  }
  Future<void> _resetDatabase() async {
    final confirm = await showDialog<bool>(context: context, builder: (ctx)=> AlertDialog(title: const Text('Reset Database'), content: const Text('Semua data akan dihapus permanen. Yakin?'), actions: [TextButton(onPressed: ()=>Navigator.pop(ctx,false), child: const Text('Batal')), FilledButton(onPressed: ()=>Navigator.pop(ctx,true), style: FilledButton.styleFrom(backgroundColor: AppTheme.rose), child: const Text('Hapus Semua'))]));
    if(confirm==true){ final db=ref.read(databaseProvider); await db.delete(db.planAllocationSources).go(); await db.delete(db.transactions).go(); await db.delete(db.planAllocations).go(); await db.delete(db.budgets).go(); await db.delete(db.quickTemplates).go(); await db.delete(db.recurringTransactions).go(); await db.delete(db.accounts).go(); invalidateFinancialData(ref); _toast('Database direset'); }
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, this.subtitle, this.icon, required this.children});
  final String title; final String? subtitle; final IconData? icon; final List<Widget> children;
  @override
  Widget build(BuildContext context)=> Container(
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: AppTheme.borderSlate)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(16,14,16,8), child: Row(children: [if(icon!=null) Icon(icon, size:16, color: AppTheme.royalBlue), if(icon!=null) const SizedBox(width:6), Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)), if(subtitle!=null) ...[const SizedBox(width:8), Container(padding: const EdgeInsets.symmetric(horizontal:6, vertical:2), decoration: BoxDecoration(color: AppTheme.bgSlate, borderRadius: BorderRadius.circular(20)), child: Text(subtitle!, style: const TextStyle(fontSize:10, color: AppTheme.textSlate500)))]])),
      const Divider(height:1, color: AppTheme.borderSlate),
      ...children,
    ]),
  );
}
