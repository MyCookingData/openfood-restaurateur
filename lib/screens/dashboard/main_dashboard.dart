import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:openfood_models/openfood_models.dart';
import '../../services/order_alert_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/notification_settings_dialog.dart';
import '../../widgets/restaurant_plan_badge.dart';
import 'tabs/overview_tab.dart';
import 'tabs/live_orders_tab.dart';
import 'tabs/resto_info_tab.dart';
import 'tabs/resto_menu_tab.dart';
import 'tabs/resto_inventory_tab.dart';
import 'tabs/tax_assistant_tab.dart';

class MainDashboard extends StatefulWidget {
  final String restaurantId;
  const MainDashboard({super.key, required this.restaurantId});

  @override
  State<MainDashboard> createState() => _MainDashboardState();
}

class _MainDashboardState extends State<MainDashboard> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    OrderAlertService.instance.startListening(
      restaurantId: widget.restaurantId,
      onAlert: _handleOrderAlert,
    );
  }

  @override
  void didUpdateWidget(covariant MainDashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.restaurantId != widget.restaurantId) {
      OrderAlertService.instance.startListening(
        restaurantId: widget.restaurantId,
        onAlert: _handleOrderAlert,
      );
    }
  }

  @override
  void dispose() {
    OrderAlertService.instance.stopListening();
    super.dispose();
  }

  void _handleOrderAlert(OrderAlertEvent event) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: event.isNewOrder ? AppTheme.emeraldGreen : const Color(0xFF1F2A37),
          duration: const Duration(seconds: 6),
          content: Row(
            children: [
              Icon(
                event.isNewOrder ? Icons.notifications_active : Icons.sync_alt,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(event.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                    Text(event.body, style: const TextStyle(color: Colors.white70, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
          action: SnackBarAction(
            label: 'Voir',
            textColor: Colors.white,
            onPressed: () {
              OrderAlertService.instance.markAllRead();
              if (mounted) setState(() => _selectedIndex = 1);
            },
          ),
        ),
      );
  }

  void _openNotificationSettings() {
    OrderAlertService.instance.markAllRead();
    NotificationSettingsDialog.show(
      context,
      onOpenLiveOrders: () {
        if (mounted) setState(() => _selectedIndex = 1);
      },
    );
  }

  Widget _buildDisabledBanner(RestaurantModel restaurant) {
    if (restaurant.isVisibleToCustomers) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.redAccent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.55)),
      ),
      child: const Row(
        children: [
          Icon(Icons.visibility_off, color: Colors.redAccent, size: 18),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Votre restaurant est actuellement désactivé par l’administration et masqué aux clients. Contactez OpenFood pour le réactiver.',
              style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpiredPlanBanner(RestaurantModel restaurant) {
    if (!restaurant.isPlanExpired) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.55)),
      ),
      child: Row(
        children: [
          const Icon(Icons.timer_off_outlined, color: Colors.amberAccent, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Votre formule « ${restaurant.displayPlanBadgeLabel} » a expiré. Le barème standard (${restaurant.effectiveFeeShareRule.platformCommissionPercent % 1 == 0 ? restaurant.effectiveFeeShareRule.platformCommissionPercent.toInt() : restaurant.effectiveFeeShareRule.platformCommissionPercent.toStringAsFixed(1)} %) s’applique automatiquement jusqu’au renouvellement.',
              style: const TextStyle(color: Colors.white, fontSize: 12.2, fontWeight: FontWeight.w500),
            ),
          ),
          TextButton(
            onPressed: () => showPlanDetailsModal(context, restaurant),
            child: const Text('Détails', style: TextStyle(color: Colors.amberAccent)),
          ),
        ],
      ),
    );
  }

  Widget _buildBodyWithBanner(RestaurantModel restaurant, Widget child) {
    if (restaurant.isVisibleToCustomers && !restaurant.isPlanExpired) return child;
    return Column(
      children: [
        if (!restaurant.isVisibleToCustomers) _buildDisabledBanner(restaurant),
        if (restaurant.isPlanExpired) _buildExpiredPlanBanner(restaurant),
        Expanded(child: child),
      ],
    );
  }

  Widget _buildAlertActionButton({required bool compact}) {
    return ListenableBuilder(
      listenable: OrderAlertService.instance,
      builder: (context, _) {
        final svc = OrderAlertService.instance;
        final unread = svc.unreadCount;
        final icon = svc.audioBlocked
            ? Icons.volume_off_rounded
            : (svc.soundEnabled ? Icons.notifications_active_outlined : Icons.notifications_off_outlined);
        final color = svc.audioBlocked
            ? Colors.orangeAccent
            : (svc.soundEnabled ? AppTheme.emeraldGreen : Colors.white54);

        if (compact) {
          return Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                icon: Icon(icon, color: color, size: 22),
                tooltip: 'Notifications & Bip sonore',
                onPressed: _openNotificationSettings,
              ),
              if (unread > 0)
                Positioned(
                  right: 6,
                  top: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(10)),
                    child: Text('$unread', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                ),
            ],
          );
        }

        return InkWell(
          onTap: _openNotificationSettings,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: color.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Icon(icon, color: color, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        svc.audioBlocked ? 'Activer le bip' : (svc.soundEnabled ? 'Bip & Alertes ON' : 'Bip coupé'),
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        svc.soundEnabled ? 'Vol ${(svc.volume * 100).round()}% • ${svc.beepDurationSec.toStringAsFixed(1)}s' : 'Cliquez pour régler',
                        style: const TextStyle(color: Colors.white60, fontSize: 10),
                      ),
                    ],
                  ),
                ),
                if (unread > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(10)),
                    child: Text('$unread', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _getTabTitle(int index) {
    switch (index) {
      case 0: return "Vue d'ensemble";
      case 1: return "Commandes en direct";
      case 2: return "Infos Restaurant";
      case 3: return "Menu & Options";
      case 4: return "Disponibilité (Stock)";
      case 5: return "Taxes & Déclarations";
      default: return "";
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('restaurants').doc(widget.restaurantId).snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(
            backgroundColor: AppTheme.darkBackground,
            body: Center(child: CircularProgressIndicator(color: AppTheme.emeraldGreen)),
          );
        }

        if (!snapshot.data!.exists) {
          return Scaffold(
            backgroundColor: AppTheme.darkBackground,
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.warning_amber_rounded, color: Colors.orangeAccent, size: 60),
                  const SizedBox(height: 16),
                  const Text('Restaurant introuvable.', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => FirebaseAuth.instance.signOut(),
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.emeraldGreen),
                    child: const Text('Se déconnecter'),
                  )
                ],
              ),
            ),
          );
        }

        final data = snapshot.data!.data() as Map<String, dynamic>;
        data['id'] = snapshot.data!.id;
        final restaurant = RestaurantModel.fromJson(data);

        final List<Widget> tabs = [
          OverviewTab(restaurant: restaurant),
          LiveOrdersTab(restaurant: restaurant),
          RestoInfoTab(restaurant: restaurant),
          RestoMenuTab(restaurant: restaurant),
          RestoInventoryTab(restaurant: restaurant),
          RestoTaxAssistantTab(restaurant: restaurant),
        ];

        return LayoutBuilder(
          builder: (context, constraints) {
            final isMobile = constraints.maxWidth < 900;

            if (isMobile) {
              return Scaffold(
                backgroundColor: AppTheme.darkBackground,
                appBar: AppBar(
                  backgroundColor: AppTheme.darkBackground,
                  elevation: 0,
                  iconTheme: const IconThemeData(color: Colors.white),
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              restaurant.name.toUpperCase(),
                              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          RestaurantPlanBadge(
                            restaurant: restaurant,
                            compact: true,
                            onTap: () => showPlanDetailsModal(context, restaurant),
                          ),
                        ],
                      ),
                      Text(
                        _getTabTitle(_selectedIndex),
                        style: const TextStyle(color: AppTheme.emeraldGreen, fontSize: 12),
                      ),
                    ],
                  ),
                  actions: [
                    _buildAlertActionButton(compact: true),
                    IconButton(
                      icon: const Icon(Icons.logout, color: Colors.white70),
                      tooltip: 'Se déconnecter',
                      onPressed: () => FirebaseAuth.instance.signOut(),
                    ),
                  ],
                ),
                drawer: Drawer(
                  backgroundColor: AppTheme.darkBackground,
                  child: SafeArea(
                    child: _buildSidebarContent(restaurant, isDrawer: true),
                  ),
                ),
                body: SafeArea(
                  child: _buildBodyWithBanner(restaurant, tabs[_selectedIndex]),
                ),
              );
            }

            return Scaffold(
              backgroundColor: AppTheme.darkBackground,
              body: Row(
                children: [
                  // Sidebar Desktop
                  Container(
                    width: 260,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [AppTheme.darkBackground, AppTheme.lighterDarkBackground],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                      border: Border(right: BorderSide(color: Colors.white12)),
                    ),
                    child: _buildSidebarContent(restaurant, isDrawer: false),
                  ),
                  // Contenu Principal
                  Expanded(
                    child: _buildBodyWithBanner(restaurant, tabs[_selectedIndex]),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSidebarContent(RestaurantModel restaurant, {required bool isDrawer}) {
    return Column(
      children: [
        SizedBox(height: isDrawer ? 20 : 36),
        const Icon(Icons.storefront, color: AppTheme.emeraldGreen, size: 44),
        const SizedBox(height: 12),
        const Text(
          'Restaurateur',
          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Text(
            restaurant.name.toUpperCase(),
            style: const TextStyle(color: Colors.white54, fontSize: 11),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: RestaurantPlanBadge(
            restaurant: restaurant,
            showValiditySubtitle: true,
            onTap: () => showPlanDetailsModal(context, restaurant),
          ),
        ),
        const SizedBox(height: 14),
        _buildAlertActionButton(compact: false),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              _buildNavItem(Icons.dashboard_rounded, "Vue d'ensemble", 0, isDrawer),
              _buildNavItem(Icons.receipt_long_rounded, 'Commandes en direct', 1, isDrawer),
              _buildNavItem(Icons.info_outline, 'Infos Restaurant', 2, isDrawer),
              _buildNavItem(Icons.restaurant_menu_rounded, 'Menu & Options', 3, isDrawer),
              _buildNavItem(Icons.inventory_2_outlined, 'Disponibilité (Stock)', 4, isDrawer),
              _buildNavItem(Icons.account_balance_outlined, 'Taxes & Déclarations', 5, isDrawer),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white10),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.code_rounded, color: AppTheme.emeraldGreen, size: 16),
                  SizedBox(width: 8),
                  Text(
                    "Cooking Data",
                    style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              SizedBox(height: 4),
              Text(
                "Propulsé par Cooking Data • Solutions Numériques & IA en Martinique 🇲🇶",
                style: TextStyle(color: Colors.white38, fontSize: 9.5),
              ),
            ],
          ),
        ),
        const Divider(color: Colors.white12),
        ListTile(
          leading: const Icon(Icons.logout, color: Colors.white54),
          title: const Text('Déconnexion', style: TextStyle(color: Colors.white54)),
          onTap: () async {
            await FirebaseAuth.instance.signOut();
          },
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildNavItem(IconData icon, String title, int index, bool isDrawer) {
    final isSelected = _selectedIndex == index;
    return ListTile(
      leading: Icon(icon, color: isSelected ? AppTheme.emeraldGreen : Colors.white54),
      title: Text(
        title,
        style: TextStyle(
          color: isSelected ? Colors.white : Colors.white54,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      selected: isSelected,
      onTap: () {
        if (isDrawer) {
          Navigator.of(context).pop();
        }
        setState(() => _selectedIndex = index);
      },
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      selectedTileColor: Colors.white.withValues(alpha: 0.05),
    );
  }
}
