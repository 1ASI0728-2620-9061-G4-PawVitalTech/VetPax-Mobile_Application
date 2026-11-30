import 'dart:async';
import 'package:flutter/material.dart';
import 'package:vetpax_frontend/app/pages/citas_tab.dart';
import 'package:vetpax_frontend/core/di/injector.dart';
import 'package:vetpax_frontend/core/realtime/realtime_service.dart';
import 'package:vetpax_frontend/features/auth/domain/repositories/auth_repository.dart';
import 'package:vetpax_frontend/features/vetpax/presentation/pages/owner_tabs.dart';
import 'package:vetpax_frontend/features/vetpax/presentation/pets/pets_tab.dart'
    as pets;
import 'package:persistent_bottom_nav_bar/persistent_bottom_nav_bar.dart';

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> with WidgetsBindingObserver {
  late PersistentTabController _controller;
  final _realtime = injector<RealtimeService>();
  StreamSubscription<void>? _sessionSubscription;
  int _petsRevision = 0;

  @override
  void initState() {
    super.initState();
    _controller = PersistentTabController(initialIndex: 0);
    WidgetsBinding.instance.addObserver(this);
    _sessionSubscription = _realtime.sessionEnded.listen((_) async {
      if (!mounted) return;
      final navigator = Navigator.of(context, rootNavigator: true);
      await injector<AuthRepository>().logout();
      if (!mounted) return;
      navigator.pushNamedAndRemoveUntil('/login', (_) => false);
    });
    _realtime.start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _realtime.start();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _realtime.stop();
    }
  }

  List<Widget> _buildScreens() {
    return [
      DashboardTab(
        onNavigate: _controller.jumpToTab,
        petsRevision: _petsRevision,
      ),
      pets.PetsTab(onPetsChanged: () => setState(() => _petsRevision++)),
      const CitasTab(),
      TreatmentsTab(petsRevision: _petsRevision),
      const ProfileTab(),
    ];
  }

  List<PersistentBottomNavBarItem> _navBarsItems() {
    return [
      PersistentBottomNavBarItem(
        icon: const Icon(Icons.home_outlined),
        inactiveIcon: const Icon(Icons.home),
        title: 'Inicio',
        activeColorPrimary: const Color(0xFF1DB9A9),
        inactiveColorPrimary: const Color(0xFF6B7280),
      ),
      PersistentBottomNavBarItem(
        icon: const Icon(Icons.pets_outlined),
        inactiveIcon: const Icon(Icons.pets),
        title: 'Mascotas',
        activeColorPrimary: const Color(0xFF1DB9A9),
        inactiveColorPrimary: const Color(0xFF6B7280),
      ),
      PersistentBottomNavBarItem(
        icon: const Icon(Icons.calendar_month_outlined),
        inactiveIcon: const Icon(Icons.calendar_month),
        title: 'Citas',
        activeColorPrimary: const Color(0xFF1DB9A9),
        inactiveColorPrimary: const Color(0xFF6B7280),
      ),
      PersistentBottomNavBarItem(
        icon: const Icon(Icons.medical_services_outlined),
        inactiveIcon: const Icon(Icons.medical_services),
        title: 'Cuidados',
        activeColorPrimary: const Color(0xFF1DB9A9),
        inactiveColorPrimary: const Color(0xFF6B7280),
      ),
      PersistentBottomNavBarItem(
        icon: const Icon(Icons.person_outline),
        inactiveIcon: const Icon(Icons.person),
        title: 'Perfil',
        activeColorPrimary: const Color(0xFF1DB9A9),
        inactiveColorPrimary: const Color(0xFF6B7280),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return PersistentTabView(
      context,
      controller: _controller,
      screens: _buildScreens(),
      items: _navBarsItems(),
      confineToSafeArea: true,
      backgroundColor: Colors.white,
      handleAndroidBackButtonPress: true,
      resizeToAvoidBottomInset: true,
      stateManagement: true,
      hideNavigationBarWhenKeyboardAppears: true,
      navBarStyle: NavBarStyle.style3,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sessionSubscription?.cancel();
    _realtime.stop();
    _controller.dispose();
    super.dispose();
  }
}
