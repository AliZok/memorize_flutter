import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../theme/app_colors.dart';
import '../widgets/loading_progress_bar.dart';
import '../widgets/logo_data.dart';
import 'player_screen.dart';


class LandingScreen extends StatelessWidget {
  const LandingScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final active = provider.selectedPlaylist;
    final loading = provider.isLoading;
    void open(bool categories) => Navigator.of(context).pushReplacement(
      MaterialPageRoute(settings: const RouteSettings(name: 'player'), builder: (_) => PlayerScreen(openCategories: categories)));
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.secondary, AppColors.secondary])),
        child: SafeArea(child: Stack(children: [
          if (loading) const Positioned(top:0,left:0,right:0,child: LoadingProgressBar()),
          Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: Container(
            constraints: const BoxConstraints(maxWidth: 560),
            padding: const EdgeInsets.fromLTRB(28,30,28,28),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha:.88), borderRadius: BorderRadius.circular(32), boxShadow: const [BoxShadow(color: Color(0x551173C6), blurRadius: 36, offset: Offset(0,18))]),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ClipRRect(borderRadius: BorderRadius.circular(28), child: Image.memory(base64Decode(memorizeLogoBase64), width: 210, height: 210, fit: BoxFit.cover)),
              const SizedBox(height: 20),
              const Text('راحت به یادآر...', textAlign: TextAlign.center, style: TextStyle(fontSize: 42, fontWeight: FontWeight.w900, color: Color(0xFF123A63))),
              const Text('MEMORIZE ME', style: TextStyle(color: AppColors.text2, fontWeight: FontWeight.w800, letterSpacing: 2)),
              const SizedBox(height: 20),
              Container(padding: const EdgeInsets.symmetric(horizontal:16,vertical:10), decoration: BoxDecoration(color: AppColors.secondary.withValues(alpha:.35), border: Border.all(color: AppColors.secondary), borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.playlist_play, size:20, color: AppColors.text2),
                  const SizedBox(width:8),
                  Flexible(child: Text(loading ? 'در حال آماده‌سازی پلی‌لیست...' : active != null ? 'پلی‌لیست فعال: ${active.title}' : 'آماده‌ی شروع', style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF245B7D)))),
                ])),
              const SizedBox(height: 20),
              LayoutBuilder(builder: (context, c) {
                final buttons = [
                  _LandingButton(label:'دیدن عبارات', sub:'VIEW PHRASES', icon:Icons.format_list_bulleted, bg:AppColors.secondary, fg:const Color(0xFF123A63), onTap:()=>open(true)),
                  _LandingButton(label:'شروع', sub:'START', icon:Icons.play_arrow, bg:AppColors.text2, fg:Colors.white, onTap:()=>open(false)),
                ];
                return c.maxWidth < 430 ? Column(children:[buttons[0],const SizedBox(height:14),buttons[1]]) : Row(children:[Expanded(child:buttons[0]),const SizedBox(width:14),Expanded(child:buttons[1])]);
              }),
            ]),
          ))),
        ])),
      ),
    );
  }
}
class _LandingButton extends StatelessWidget {
  const _LandingButton({required this.label,required this.sub,required this.icon,required this.bg,required this.fg,required this.onTap});
  final String label; final String sub; final IconData icon; final Color bg; final Color fg; final VoidCallback onTap;
  @override Widget build(BuildContext context) => SizedBox(height:104, child: FilledButton(
    onPressed:onTap, style:FilledButton.styleFrom(backgroundColor:bg, foregroundColor:fg, shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(24), side:const BorderSide(color:AppColors.text2,width:2))),
    child: Column(mainAxisAlignment:MainAxisAlignment.center, children:[Icon(icon,size:30),Text(label,style:const TextStyle(fontSize:23,fontWeight:FontWeight.w900)),Text(sub,style:const TextStyle(fontSize:11,letterSpacing:1.2))]),
  ));
}
