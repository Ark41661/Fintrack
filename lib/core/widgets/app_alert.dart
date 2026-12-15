import 'package:fintrack/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

Future<void> showErrorAlert(BuildContext context, {required String title, required String message}) {
  return showDialog<void>(context: context, builder: (ctx)=> AlertDialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    title: Row(children: [Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: AppTheme.roseBg, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.error_outline, size: 18, color: AppTheme.rose)), const SizedBox(width: 10), Expanded(child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)))]),
    content: Text(message, style: const TextStyle(fontSize: 12, color: AppTheme.textSlate600, height: 1.4)),
    actions: [FilledButton(onPressed: ()=> Navigator.pop(ctx), style: FilledButton.styleFrom(backgroundColor: AppTheme.rose, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), child: const Text('Mengerti'))],
  ));
}

Future<void> showWarningAlert(BuildContext context, {required String title, required String message}) {
  return showDialog<void>(context: context, builder: (ctx)=> AlertDialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    title: Row(children: [Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.warning_amber_rounded, size: 18, color: Color(0xFFD97706))), const SizedBox(width: 10), Expanded(child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)))]),
    content: Text(message, style: const TextStyle(fontSize: 12, color: AppTheme.textSlate600, height: 1.4)),
    actions: [FilledButton(onPressed: ()=> Navigator.pop(ctx), style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD97706), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), child: const Text('Mengerti'))],
  ));
}

Future<void> showSuccessAlert(BuildContext context, {required String title, required String message}) {
  return showDialog<void>(context: context, builder: (ctx)=> AlertDialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    title: Row(children: [Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: AppTheme.emeraldBg, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.check_circle, size: 18, color: AppTheme.emerald)), const SizedBox(width: 10), Expanded(child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)))]),
    content: Text(message, style: const TextStyle(fontSize: 12, color: AppTheme.textSlate600, height: 1.4)),
    actions: [FilledButton(onPressed: ()=> Navigator.pop(ctx), style: FilledButton.styleFrom(backgroundColor: AppTheme.emerald, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), child: const Text('OK'))],
  ));
}

Future<bool> showConfirmAlert(BuildContext context, {required String title, required String message, String confirmText='Hapus', Color confirmColor=AppTheme.rose}) async {
  final res = await showDialog<bool>(context: context, builder: (ctx)=> AlertDialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    title: Row(children: [Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: confirmColor==AppTheme.rose? AppTheme.roseBg: AppTheme.royalBlueSoftBg, borderRadius: BorderRadius.circular(10)), child: Icon(confirmColor==AppTheme.rose? Icons.delete_outline: Icons.help_outline, size: 18, color: confirmColor)), const SizedBox(width: 10), Expanded(child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)))]),
    content: Text(message, style: const TextStyle(fontSize: 12, color: AppTheme.textSlate600, height: 1.4)),
    actions: [TextButton(onPressed: ()=> Navigator.pop(ctx,false), child: const Text('Batal')), FilledButton(onPressed: ()=> Navigator.pop(ctx,true), style: FilledButton.styleFrom(backgroundColor: confirmColor, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), child: Text(confirmText))],
  ));
  return res==true;
}
