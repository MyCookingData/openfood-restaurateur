import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:openfood_models/openfood_models.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/glass_container.dart';
import '../../../widgets/restaurant_plan_badge.dart';

class OverviewTab extends StatelessWidget {
  final RestaurantModel restaurant;
  const OverviewTab({super.key, required this.restaurant});

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final startOfDay = DateTime(today.year, today.month, today.day);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 650;
        final isTablet = constraints.maxWidth < 1000;
        final horizontalPadding = isMobile ? 16.0 : 24.0;

        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Tableau de bord - ${restaurant.name}',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: isMobile ? 22 : 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  RestaurantPlanBadge(
                    restaurant: restaurant,
                    onTap: () => showPlanDetailsModal(context, restaurant),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _buildPlanSummaryCard(context, restaurant, isMobile),
              const SizedBox(height: 18),
              StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('orders')
                    .where('restaurantId', isEqualTo: restaurant.id)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const SizedBox(
                      height: 200,
                      child: Center(child: CircularProgressIndicator(color: AppTheme.emeraldGreen)),
                    );
                  }
                  if (snapshot.hasError) {
                    return const Center(
                      child: Text("Erreur de chargement des données", style: TextStyle(color: Colors.red)),
                    );
                  }

                  final allOrders = snapshot.data?.docs.map((doc) => OrderModel.fromFirestore(doc)).toList() ?? [];
                  final todaysOrders = allOrders.where((order) => order.createdAt.isAfter(startOfDay)).toList();

                  final double totalRevenueToday = todaysOrders.fold(0, (sum, order) => sum + order.totalAmount);
                  final int pendingOrders = todaysOrders.where((o) => o.status == 0).length;
                  final int completedOrders = todaysOrders.where((o) => o.status == 3).length;

                  // Cartes KPI
                  final kpiWidgets = [
                    _buildKPI("Chiffre d'Affaires (Jour)", "${totalRevenueToday.toStringAsFixed(2)} €", Icons.monetization_on, AppTheme.emeraldGreen, isMobile),
                    _buildKPI("Commandes en attente", "$pendingOrders", Icons.timer, Colors.orangeAccent, isMobile),
                    _buildKPI("Commandes livrées", "$completedOrders", Icons.check_circle, Colors.blueAccent, isMobile),
                  ];

                  Widget kpisRow;
                  if (isMobile) {
                    kpisRow = Column(
                      children: kpiWidgets.map((w) => Padding(padding: const EdgeInsets.only(bottom: 12), child: w)).toList(),
                    );
                  } else {
                    kpisRow = Row(
                      children: kpiWidgets.map((w) => Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: w))).toList(),
                    );
                  }

                  // Section Graphique + Commandes Récentes
                  final chartWidget = GlassContainer(
                    padding: EdgeInsets.all(isMobile ? 16 : 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Évolution des ventes (Semaine)",
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(height: 220, child: _buildChart(allOrders)),
                      ],
                    ),
                  );

                  final recentOrdersWidget = GlassContainer(
                    padding: EdgeInsets.all(isMobile ? 16 : 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Commandes Récentes",
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 14),
                        if (todaysOrders.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: Text("Aucune commande aujourd'hui", style: TextStyle(color: Colors.white54, fontSize: 13)),
                            ),
                          )
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: todaysOrders.length > 5 ? 5 : todaysOrders.length,
                            separatorBuilder: (_, __) => const Divider(color: Colors.white12),
                            itemBuilder: (context, index) {
                              todaysOrders.sort((a, b) => b.createdAt.compareTo(a.createdAt));
                              final order = todaysOrders[index];
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: CircleAvatar(
                                  backgroundColor: _getStatusColor(order.status).withValues(alpha: 0.2),
                                  child: Icon(Icons.receipt, color: _getStatusColor(order.status), size: 18),
                                ),
                                title: Text(
                                  "#${order.id.length >= 6 ? order.id.substring(0, 6).toUpperCase() : order.id}",
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                                subtitle: Text(
                                  DateFormat('HH:mm').format(order.createdAt),
                                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                                ),
                                trailing: Text(
                                  "${order.totalAmount.toStringAsFixed(2)} €",
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  );

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      kpisRow,
                      const SizedBox(height: 20),
                      if (isTablet) ...[
                        chartWidget,
                        const SizedBox(height: 20),
                        recentOrdersWidget,
                      ] else ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 3, child: chartWidget),
                            const SizedBox(width: 20),
                            Expanded(flex: 2, child: recentOrdersWidget),
                          ],
                        ),
                      ],
                      const SizedBox(height: 24),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPlanSummaryCard(
    BuildContext context,
    RestaurantModel restaurant,
    bool isMobile,
  ) {
    final effectiveRule = restaurant.effectiveFeeShareRule;
    final commStr = effectiveRule.feeShareMode == FeeShareModes.commission
        ? '${effectiveRule.platformCommissionPercent % 1 == 0 ? effectiveRule.platformCommissionPercent.toInt() : effectiveRule.platformCommissionPercent.toStringAsFixed(1)} %'
        : '0 %';
    final subStr = restaurant.isPlanExpired
        ? 'Expiré'
        : RestaurantPlanHelper.formatPriceLabelFr(
            restaurant.planSubscriptionPrice,
            restaurant.planBillingCycle,
          );
    final validityStr = restaurant.hasAssignedPlan
        ? RestaurantPlanHelper.formatValidityFr(
            durationType: restaurant.planDurationType,
            expiresAt: restaurant.planExpiresAt,
          )
        : 'Barème standard';

    return GlassContainer(
      padding: EdgeInsets.all(isMobile ? 12 : 16),
      child: Wrap(
        spacing: 16,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Wrap(
            spacing: 14,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Commission : $commStr',
                style: const TextStyle(color: AppTheme.emeraldGreen, fontWeight: FontWeight.bold, fontSize: 13),
              ),
              Text(
                'Abonnement : $subStr',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
              ),
              Text(
                validityStr,
                style: TextStyle(
                  color: restaurant.isPlanExpired
                      ? Colors.redAccent
                      : (restaurant.isPlanExpiringSoon ? Colors.orangeAccent : Colors.white70),
                  fontSize: 12.5,
                ),
              ),
              if (restaurant.effectiveFeaturedInApp)
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.star_rounded, color: Colors.amberAccent, size: 15),
                    SizedBox(width: 4),
                    Text(
                      'Mis en avant',
                      style: TextStyle(color: Colors.amberAccent, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              if (restaurant.planCommunicationLevel.isNotEmpty)
                Text(
                  'Comm. (indicatif) : ${restaurant.planCommunicationLevel}',
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
            ],
          ),
          OutlinedButton.icon(
            onPressed: () => showPlanDetailsModal(context, restaurant),
            icon: const Icon(Icons.info_outline, size: 15, color: AppTheme.emeraldGreen),
            label: const Text('Voir le détail', style: TextStyle(color: Colors.white, fontSize: 12)),
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: AppTheme.emeraldGreen.withValues(alpha: 0.5)),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKPI(String title, String value, IconData icon, Color color, bool isMobile) {
    return GlassContainer(
      padding: EdgeInsets.all(isMobile ? 14 : 20),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(isMobile ? 10 : 14),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color, size: isMobile ? 24 : 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: isMobile ? 20 : 24,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildChart(List<OrderModel> orders) {
    final now = DateTime.now();
    final Map<int, double> salesByDay = {for (var i = 0; i < 7; i++) i: 0};

    for (var order in orders) {
      if (order.status == 4) continue;
      final diff = now.difference(order.createdAt).inDays;
      if (diff >= 0 && diff < 7) {
        salesByDay[6 - diff] = (salesByDay[6 - diff] ?? 0) + order.totalAmount;
      }
    }

    final spots = salesByDay.entries.map((e) => FlSpot(e.key.toDouble(), e.value)).toList();

    return LineChart(
      LineChartData(
        gridData: const FlGridData(show: false),
        titlesData: const FlTitlesData(
          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: AppTheme.emeraldGreen,
            barWidth: 3.5,
            isStrokeCapRound: true,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: AppTheme.emeraldGreen.withValues(alpha: 0.2),
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(int status) {
    switch (status) {
      case 0: return Colors.redAccent;
      case 1: return Colors.orangeAccent;
      case 2: return Colors.blueAccent;
      case 3: return AppTheme.emeraldGreen;
      default: return Colors.grey;
    }
  }
}
