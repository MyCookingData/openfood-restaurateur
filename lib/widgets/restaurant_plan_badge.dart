import 'package:flutter/material.dart';
import 'package:openfood_models/openfood_models.dart';
import '../theme/app_theme.dart';

IconData planBadgeIconData(String? key) {
  switch (RestaurantPlanHelper.normalizeIconKey(key)) {
    case PlanBadgeIcons.star:
      return Icons.star_rounded;
    case PlanBadgeIcons.workspacePremium:
      return Icons.workspace_premium_rounded;
    case PlanBadgeIcons.diamond:
      return Icons.diamond_outlined;
    case PlanBadgeIcons.rocket:
      return Icons.rocket_launch_outlined;
    case PlanBadgeIcons.bolt:
      return Icons.bolt_rounded;
    case PlanBadgeIcons.militaryTech:
      return Icons.military_tech_rounded;
    case PlanBadgeIcons.verified:
      return Icons.verified_rounded;
    case PlanBadgeIcons.fire:
      return Icons.local_fire_department_rounded;
    case PlanBadgeIcons.store:
    default:
      return Icons.storefront_rounded;
  }
}

Color planBadgeColor(String? hex) {
  return Color(RestaurantPlanHelper.parseHexColorInt(hex));
}

class RestaurantPlanBadge extends StatelessWidget {
  final RestaurantModel restaurant;
  final bool compact;
  final bool showValiditySubtitle;
  final VoidCallback? onTap;

  const RestaurantPlanBadge({
    super.key,
    required this.restaurant,
    this.compact = false,
    this.showValiditySubtitle = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bool isExpired = restaurant.isPlanExpired;
    final bool isExpiringSoon = !isExpired && restaurant.isPlanExpiringSoon;
    final Color baseColor = isExpired
        ? Colors.redAccent
        : planBadgeColor(restaurant.planBadgeColor ?? PlanBadgeColors.emerald);
    final String label = isExpired
        ? '${restaurant.displayPlanBadgeLabel} (Expiré)'
        : restaurant.displayPlanBadgeLabel;
    final String validity = RestaurantPlanHelper.formatValidityFr(
      durationType: restaurant.planDurationType,
      expiresAt: restaurant.planExpiresAt,
    );

    final badge = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 11,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: baseColor.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: baseColor.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isExpired
                ? Icons.timer_off_outlined
                : planBadgeIconData(restaurant.planBadgeIcon),
            size: compact ? 12.5 : 15,
            color: baseColor,
          ),
          SizedBox(width: compact ? 4 : 6),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: baseColor,
                    fontSize: compact ? 10.5 : 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (showValiditySubtitle)
                  Text(
                    restaurant.hasAssignedPlan ? validity : 'Barème standard',
                    style: TextStyle(
                      color: isExpired
                          ? Colors.redAccent
                          : (isExpiringSoon
                              ? Colors.orangeAccent
                              : Colors.white60),
                      fontSize: compact ? 9 : 10,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return badge;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: badge,
    );
  }
}

Future<void> showPlanDetailsModal(
  BuildContext context,
  RestaurantModel restaurant,
) {
  final bool isExpired = restaurant.isPlanExpired;
  final effectiveRule = restaurant.effectiveFeeShareRule;
  final String commText;
  if (effectiveRule.feeShareMode == FeeShareModes.fullTotal) {
    commText = '0 % (100 % du total reversé)';
  } else if (effectiveRule.feeShareMode == FeeShareModes.foodOnly) {
    commText = '0 % sur le panier';
  } else {
    final pct = effectiveRule.platformCommissionPercent % 1 == 0
        ? '${effectiveRule.platformCommissionPercent.toInt()} %'
        : '${effectiveRule.platformCommissionPercent.toStringAsFixed(2).replaceAll('.', ',')} %';
    commText = effectiveRule.platformCommissionFixed > 0
        ? '$pct + ${effectiveRule.platformCommissionFixed.toStringAsFixed(2).replaceAll('.', ',')} € / cmd'
        : '$pct sur le panier';
  }

  final String subText = isExpired
      ? 'Expiré (barème standard appliqué)'
      : RestaurantPlanHelper.formatPriceLabelFr(
          restaurant.planSubscriptionPrice,
          restaurant.planBillingCycle,
        );
  final String validityText = restaurant.hasAssignedPlan
      ? RestaurantPlanHelper.formatValidityFr(
          durationType: restaurant.planDurationType,
          expiresAt: restaurant.planExpiresAt,
        )
      : 'Durée infinie (barème standard)';

  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF131B16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Colors.white12),
      ),
      title: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Ma Formule OpenFood',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                RestaurantPlanBadge(
                  restaurant: restaurant,
                  showValiditySubtitle: true,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(ctx).pop(),
            icon: const Icon(Icons.close, color: Colors.white60),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isExpired)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.5),
                    ),
                  ),
                  child: const Text(
                    'Votre formule à durée limitée a expiré. Le barème standard s\'applique automatiquement jusqu\'au renouvellement avec OpenFood.',
                    style: TextStyle(color: Colors.white, fontSize: 12.2),
                  ),
                ),
              _detailRow(Icons.percent_rounded, 'Commission active', commText,
                  AppTheme.emeraldGreen),
              _detailRow(Icons.euro_rounded, 'Abonnement plateforme', subText,
                  Colors.white),
              _detailRow(Icons.event_outlined, 'Validité', validityText,
                  isExpired ? Colors.redAccent : Colors.white70),
              _detailRow(
                Icons.star_rounded,
                'Mise en avant app',
                restaurant.effectiveFeaturedInApp
                    ? 'Active (priorité ${restaurant.effectiveHighlightPriority}/100)'
                    : (restaurant.effectiveHighlightPriority > 0
                        ? 'Priorité ${restaurant.effectiveHighlightPriority}/100'
                        : 'Standard'),
                restaurant.effectiveFeaturedInApp
                    ? Colors.amberAccent
                    : Colors.white70,
              ),
              const SizedBox(height: 8),
              Text(
                RestaurantFeeShareHelper.describeRuleFr(effectiveRule),
                style: const TextStyle(color: Colors.white54, fontSize: 11.5),
              ),
              if (restaurant.planCommunicationLevel.isNotEmpty ||
                  restaurant.planCommunicationPostsPerMonth > 0 ||
                  restaurant.planCommunicationPushPerMonth > 0 ||
                  restaurant.planCommunicationDetails.isNotEmpty ||
                  restaurant.planCustomPerks.isNotEmpty) ...[
                const Divider(color: Colors.white12, height: 24),
                Row(
                  children: [
                    const Icon(Icons.campaign_outlined,
                        color: Colors.amberAccent, size: 17),
                    const SizedBox(width: 6),
                    const Text(
                      'Communication & Avantages',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amberAccent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.amberAccent.withValues(alpha: 0.5),
                        ),
                      ),
                      child: const Text(
                        'INDICATIF',
                        style: TextStyle(
                          color: Colors.amberAccent,
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (restaurant.planCommunicationLevel.isNotEmpty)
                  Text(
                    'Niveau : ${restaurant.planCommunicationLevel}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (restaurant.planCommunicationPostsPerMonth > 0 ||
                    restaurant.planCommunicationPushPerMonth > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      '${restaurant.planCommunicationPostsPerMonth} post(s) réseaux / mois • ${restaurant.planCommunicationPushPerMonth} notification(s) push / mois',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ),
                if (restaurant.planCommunicationDetails.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      restaurant.planCommunicationDetails,
                      style: const TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                  ),
                if (restaurant.planCustomPerks.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ...restaurant.planCustomPerks.map(
                    (perk) => Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle_outline,
                              color: AppTheme.emeraldGreen, size: 14),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              perk,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      actions: [
        ElevatedButton(
          onPressed: () => Navigator.of(ctx).pop(),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.emeraldGreen,
            foregroundColor: Colors.white,
          ),
          child: const Text('Fermer'),
        ),
      ],
    ),
  );
}

Widget _detailRow(IconData icon, String label, String value, Color valueColor) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Icon(icon, size: 16, color: Colors.white54),
        const SizedBox(width: 8),
        Text('$label : ', style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: valueColor,
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );
}
