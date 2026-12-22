import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:openfood_models/openfood_models.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/csv_downloader.dart';
import '../../../widgets/glass_container.dart';

enum _TaxPeriod { month, lastMonth, quarter, lastQuarter, year, all, custom }

enum _RestoTaxSubTab { vatAndCharges, guide, journal }

/// Restaurateur tax & VAT declaration assistant tailored to Martinique / DROM
/// and mainland France tax regimes (CA3/CA12, Franchise Art. 293 B, Micro URSSAF).
class RestoTaxAssistantTab extends StatefulWidget {
  final RestaurantModel restaurant;
  const RestoTaxAssistantTab({super.key, required this.restaurant});

  @override
  State<RestoTaxAssistantTab> createState() => _RestoTaxAssistantTabState();
}

class _RestoTaxAssistantTabState extends State<RestoTaxAssistantTab> {
  static const List<TaxTerritory> _geoTerritories = [
    TaxTerritory.dromMartiniqueGuadeloupeReunion,
    TaxTerritory.franceMetropolitaine,
    TaxTerritory.guyaneMayotte,
  ];

  late Stream<QuerySnapshot> _ordersStream;
  _TaxPeriod _period = _TaxPeriod.month;
  DateTime _anchorDate = DateTime.now();
  DateTimeRange? _customRange;
  TaxTerritory _territory = TaxTerritory.dromMartiniqueGuadeloupeReunion;
  RestaurantTaxRegime _regime = RestaurantTaxRegime.reelAssujettiTva;
  bool _includeInProgress = false;
  bool _includeVersementLiberatoire = false;
  bool _platformChargesVat = true;
  _RestoTaxSubTab _activeSubTab = _RestoTaxSubTab.vatAndCharges;

  @override
  void initState() {
    super.initState();
    _ordersStream = _createOrdersStream(widget.restaurant.id);
  }

  @override
  void didUpdateWidget(covariant RestoTaxAssistantTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.restaurant.id != widget.restaurant.id) {
      _ordersStream = _createOrdersStream(widget.restaurant.id);
    }
  }

  Stream<QuerySnapshot> _createOrdersStream(String restaurantId) {
    return FirebaseFirestore.instance
        .collection('orders')
        .where('restaurantId', isEqualTo: restaurantId)
        .snapshots();
  }

  String _pad2(int n) => n.toString().padLeft(2, '0');
  String _fmtDate(DateTime d) => '${_pad2(d.day)}/${_pad2(d.month)}/${d.year}';
  String _fmtDateTime(DateTime d) => '${_fmtDate(d)} ${_pad2(d.hour)}:${_pad2(d.minute)}';
  String _fmtEuro(double v) => '${v.toStringAsFixed(2).replaceAll('.', ',')} €';
  String _fmtPct(double v) => TaxDeclarationHelper.formatPercent(v);

  DateTimeRange? _activeRange() {
    final now = DateTime.now();
    switch (_period) {
      case _TaxPeriod.month:
        return DateTimeRange(
          start: DateTime(_anchorDate.year, _anchorDate.month, 1),
          end: DateTime(_anchorDate.year, _anchorDate.month + 1, 0, 23, 59, 59, 999),
        );
      case _TaxPeriod.lastMonth:
        return DateTimeRange(
          start: DateTime(now.year, now.month - 1, 1),
          end: DateTime(now.year, now.month, 0, 23, 59, 59, 999),
        );
      case _TaxPeriod.quarter:
        final qIdx = (_anchorDate.month - 1) ~/ 3;
        final startMonth = qIdx * 3 + 1;
        return DateTimeRange(
          start: DateTime(_anchorDate.year, startMonth, 1),
          end: DateTime(_anchorDate.year, startMonth + 3, 0, 23, 59, 59, 999),
        );
      case _TaxPeriod.lastQuarter:
        final currentQ = (now.month - 1) ~/ 3;
        final prevQYear = currentQ == 0 ? now.year - 1 : now.year;
        final prevQStartMonth = currentQ == 0 ? 10 : (currentQ - 1) * 3 + 1;
        return DateTimeRange(
          start: DateTime(prevQYear, prevQStartMonth, 1),
          end: DateTime(prevQYear, prevQStartMonth + 3, 0, 23, 59, 59, 999),
        );
      case _TaxPeriod.year:
        return DateTimeRange(
          start: DateTime(_anchorDate.year, 1, 1),
          end: DateTime(_anchorDate.year, 12, 31, 23, 59, 59, 999),
        );
      case _TaxPeriod.all:
        return null;
      case _TaxPeriod.custom:
        if (_customRange == null) return null;
        return DateTimeRange(
          start: DateTime(_customRange!.start.year, _customRange!.start.month, _customRange!.start.day),
          end: DateTime(_customRange!.end.year, _customRange!.end.month, _customRange!.end.day, 23, 59, 59, 999),
        );
    }
  }

  String _periodLabel(DateTimeRange? range) {
    final now = DateTime.now();
    switch (_period) {
      case _TaxPeriod.month:
        return '${DriverPayoutHelper.frenchMonthNames[_anchorDate.month - 1]} ${_anchorDate.year}';
      case _TaxPeriod.lastMonth:
        final prev = DateTime(now.year, now.month - 1, 1);
        return '${DriverPayoutHelper.frenchMonthNames[prev.month - 1]} ${prev.year}';
      case _TaxPeriod.quarter:
        return 'T${((_anchorDate.month - 1) ~/ 3) + 1} ${_anchorDate.year}';
      case _TaxPeriod.lastQuarter:
        final currentQ = (now.month - 1) ~/ 3;
        final prevQYear = currentQ == 0 ? now.year - 1 : now.year;
        final prevQNum = currentQ == 0 ? 4 : currentQ;
        return 'T$prevQNum $prevQYear';
      case _TaxPeriod.year:
        return 'Année ${_anchorDate.year}';
      case _TaxPeriod.all:
        return 'Depuis le début';
      case _TaxPeriod.custom:
        if (range == null) return 'Plage personnalisée';
        return '${_fmtDate(range.start)} – ${_fmtDate(range.end)}';
    }
  }

  String _periodSlug() {
    switch (_period) {
      case _TaxPeriod.month:
        return '${_anchorDate.year}-${_pad2(_anchorDate.month)}';
      case _TaxPeriod.lastMonth:
        final prev = DateTime(DateTime.now().year, DateTime.now().month - 1, 1);
        return '${prev.year}-${_pad2(prev.month)}';
      case _TaxPeriod.quarter:
        return '${_anchorDate.year}-T${((_anchorDate.month - 1) ~/ 3) + 1}';
      case _TaxPeriod.lastQuarter:
        final now = DateTime.now();
        final currentQ = (now.month - 1) ~/ 3;
        final y = currentQ == 0 ? now.year - 1 : now.year;
        final q = currentQ == 0 ? 4 : currentQ;
        return '$y-T$q';
      case _TaxPeriod.year:
        return '${_anchorDate.year}';
      case _TaxPeriod.all:
        return 'complet';
      case _TaxPeriod.custom:
        if (_customRange == null) return 'personnalise';
        return '${_customRange!.start.year}${_pad2(_customRange!.start.month)}${_pad2(_customRange!.start.day)}_${_customRange!.end.year}${_pad2(_customRange!.end.month)}${_customRange!.end.day}';
    }
  }

  bool get _supportsAnchorStep =>
      _period == _TaxPeriod.month || _period == _TaxPeriod.quarter || _period == _TaxPeriod.year;

  void _stepAnchor(int delta) {
    setState(() {
      if (_period == _TaxPeriod.month) {
        _anchorDate = DateTime(_anchorDate.year, _anchorDate.month + delta, 1);
      } else if (_period == _TaxPeriod.quarter) {
        _anchorDate = DateTime(_anchorDate.year, _anchorDate.month + (delta * 3), 1);
      } else if (_period == _TaxPeriod.year) {
        _anchorDate = DateTime(_anchorDate.year + delta, 1, 1);
      }
    });
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final maxAllowedDate = DateTime(now.year + 2, 12, 31);
    final firstDate = DateTime(2024, 1, 1);
    final rawInitial = _customRange ??
        DateTimeRange(
          start: DateTime(now.year, now.month, 1),
          end: now,
        );
    final clampedStart = rawInitial.start.isBefore(firstDate) ? firstDate : rawInitial.start;
    final clampedEnd = rawInitial.end.isAfter(maxAllowedDate) ? maxAllowedDate : rawInitial.end;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: firstDate,
      lastDate: maxAllowedDate,
      initialDateRange: DateTimeRange(
        start: clampedStart,
        end: clampedEnd.isBefore(clampedStart) ? clampedStart : clampedEnd,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _period = _TaxPeriod.custom;
      });
    }
  }

  Future<void> _copyAmount(double amount, String label) async {
    final text = amount.toStringAsFixed(2).replaceAll('.', ',');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label copié : $text €'),
        backgroundColor: AppTheme.emeraldGreen,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _exportCsv(String fileName, String content, String label) async {
    final ok = await downloadCsvFile(fileName, content);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Export "$label" téléchargé ($fileName)' : 'Export CSV indisponible sur cet appareil.'),
        backgroundColor: ok ? AppTheme.emeraldGreen : Colors.orangeAccent,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 760;

        return StreamBuilder<QuerySnapshot>(
          stream: _ordersStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Text('Erreur Firestore : ${snapshot.error}', style: const TextStyle(color: Colors.redAccent)),
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
              return const Center(child: CircularProgressIndicator(color: AppTheme.emeraldGreen));
            }

            final range = _activeRange();
            final periodLabel = _periodLabel(range);
            final slug = _periodSlug();
            final allOrders = (snapshot.data?.docs ?? []).map((doc) => OrderModel.fromFirestore(doc)).toList();

            final filteredOrders = range == null
                ? allOrders
                : allOrders.where((o) {
                    final d = TaxDeclarationHelper.effectiveTaxDate(o);
                    return !d.isBefore(range.start) && !d.isAfter(range.end);
                  }).toList();

            final summary = TaxDeclarationHelper.buildRestaurantTaxSummary(
              restaurantId: widget.restaurant.id,
              restaurantName: widget.restaurant.name,
              orders: filteredOrders,
              rule: widget.restaurant.effectiveFeeShareRule,
              territory: _territory,
              regime: _regime,
              includeInProgress: _includeInProgress,
              includeVersementLiberatoire: _includeVersementLiberatoire,
              platformChargesVat: _platformChargesVat,
            );

            final bool vatActive = _regime.isVatLiable && !_territory.isVatExempt;

            return SingleChildScrollView(
              padding: EdgeInsets.all(isMobile ? 12.0 : 24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(isMobile: isMobile, periodLabel: periodLabel, slug: slug, summary: summary),
                  const SizedBox(height: 16),
                  _buildFiltersCard(isMobile: isMobile, periodLabel: periodLabel),
                  const SizedBox(height: 16),
                  _buildPedagogicalBanner(summary),
                  const SizedBox(height: 16),
                  _buildKpiGrid(
                    isMobile: isMobile,
                    cards: [
                      _TaxKpiCardData(
                        title: 'CA Brut Plats à déclarer (TTC)',
                        value: _fmtEuro(summary.taxableSalesTtc),
                        subtitle: vatActive
                            ? 'Base HT : ${_fmtEuro(summary.taxableSalesHt)} • ${summary.ordersCount} commandes'
                            : '${summary.ordersCount} commandes (${summary.cancelledOrdersCount} annulées exclues)',
                        color: AppTheme.emeraldGreen,
                        icon: Icons.storefront_outlined,
                        copyValue: vatActive ? summary.taxableSalesHt : summary.taxableSalesTtc,
                        copyLabel: vatActive ? 'Base HT à déclarer' : 'CA à déclarer',
                      ),
                      _TaxKpiCardData(
                        title: vatActive ? 'TVA Collectée sur ventes' : 'Franchise en base / Exonéré — 0 €',
                        value: vatActive ? _fmtEuro(summary.collectedVatTotal) : '0,00 €',
                        subtitle: vatActive
                            ? 'Ventilée sur ${summary.vatBreakdown.length} taux'
                            : 'Aucune TVA facturée ni à reverser',
                        color: Colors.lightBlueAccent,
                        icon: Icons.percent,
                        copyValue: vatActive ? summary.collectedVatTotal : null,
                        copyLabel: 'TVA Collectée',
                      ),
                      if (_regime.isMicro)
                        _TaxKpiCardData(
                          title: 'Cotisations URSSAF estimées',
                          value: _fmtEuro(summary.estimatedUrssaf),
                          subtitle: 'Taux ${_fmtPct(_regime.urssafRatePercent)}'
                              '${summary.estimatedVersementLiberatoire > 0 ? " + IR ${_fmtEuro(summary.estimatedVersementLiberatoire)}" : ""}',
                          color: Colors.orangeAccent,
                          icon: Icons.account_balance,
                          copyValue: summary.taxableSalesTtc,
                          copyLabel: 'CA Micro-entreprise',
                        )
                      else
                        _TaxKpiCardData(
                          title: 'TVA Déductible (Comm. OpenFood)',
                          value: vatActive ? _fmtEuro(summary.deductibleCommissionVat) : '0,00 €',
                          subtitle: 'Commission OpenFood : ${_fmtEuro(summary.commissionTtc)} (HT ${_fmtEuro(summary.commissionHt)})',
                          color: Colors.orangeAccent,
                          icon: Icons.receipt_long_outlined,
                          copyValue: vatActive ? summary.deductibleCommissionVat : null,
                          copyLabel: 'TVA Déductible OpenFood',
                        ),
                      _TaxKpiCardData(
                        title: _regime.isMicro
                            ? 'Total URSSAF & IR estimé'
                            : (summary.netVatDue < 0 ? 'Crédit de TVA estimé' : 'Solde TVA nette estimé'),
                        value: _regime.isMicro
                            ? _fmtEuro(summary.totalEstimatedMicroTaxes)
                            : _fmtEuro(summary.netVatDue.abs()),
                        subtitle: 'Net viré sur votre compte Stripe : ${_fmtEuro(summary.netTransferredStripe)}',
                        color: summary.netVatDue < 0 ? Colors.tealAccent : Colors.purpleAccent,
                        icon: Icons.account_balance_wallet_outlined,
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _subTabButton(
                        selected: _activeSubTab == _RestoTaxSubTab.vatAndCharges,
                        label: 'À déclarer & TVA',
                        icon: Icons.calculate_outlined,
                        onTap: () => setState(() => _activeSubTab = _RestoTaxSubTab.vatAndCharges),
                      ),
                      _subTabButton(
                        selected: _activeSubTab == _RestoTaxSubTab.guide,
                        label: 'Guide pas-à-pas',
                        icon: Icons.menu_book_outlined,
                        onTap: () => setState(() => _activeSubTab = _RestoTaxSubTab.guide),
                      ),
                      _subTabButton(
                        selected: _activeSubTab == _RestoTaxSubTab.journal,
                        label: 'Journal des ventes (${summary.ordersCount})',
                        icon: Icons.list_alt,
                        onTap: () => setState(() => _activeSubTab = _RestoTaxSubTab.journal),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (_activeSubTab == _RestoTaxSubTab.vatAndCharges)
                    _buildVatAndChargesSection(summary, vatActive, isMobile)
                  else if (_activeSubTab == _RestoTaxSubTab.guide)
                    _buildGuideSection(summary, periodLabel, vatActive, isMobile)
                  else
                    _buildJournalSection(summary),
                  const SizedBox(height: 20),
                  _buildDisclaimerFooter(),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildHeader({
    required bool isMobile,
    required String periodLabel,
    required String slug,
    required RestaurantTaxSummary summary,
  }) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.account_balance_outlined, color: AppTheme.emeraldGreen, size: 28),
                  const SizedBox(width: 10),
                  Text(
                    'Assistant Taxes & Déclarations',
                    style: TextStyle(
                      fontSize: isMobile ? 20 : 28,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.restaurant.name} • $periodLabel • ${RestaurantFeeShareHelper.describeRuleFr(widget.restaurant.effectiveFeeShareRule)}',
                style: const TextStyle(color: Colors.white60, fontSize: 12.5),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: () => _exportCsv(
                  'taxes_${widget.restaurant.id}_$slug.csv',
                  TaxDeclarationHelper.generateRestaurantTaxSummaryCsv(
                    summary: summary,
                    periodLabel: periodLabel,
                    territory: _territory,
                    regime: _regime,
                  ),
                  'Synthèse TVA',
                ),
                icon: const Icon(Icons.download, size: 16),
                label: const Text('Synthèse TVA CSV'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.emeraldGreen,
                  foregroundColor: Colors.white,
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _exportCsv(
                  'ventes_${widget.restaurant.id}_$slug.csv',
                  TaxDeclarationHelper.generateRestaurantOrdersJournalCsv(summary),
                  'Journal Ventes',
                ),
                icon: const Icon(Icons.table_chart_outlined, size: 16),
                label: const Text('Journal Ventes CSV'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.emeraldGreen,
                  side: const BorderSide(color: AppTheme.emeraldGreen),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFiltersCard({required bool isMobile, required String periodLabel}) {
    return GlassContainer(
      padding: EdgeInsets.all(isMobile ? 14 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _periodChip(_TaxPeriod.month, 'Mois'),
              _periodChip(_TaxPeriod.lastMonth, 'Mois dernier'),
              _periodChip(_TaxPeriod.quarter, 'Trimestre'),
              _periodChip(_TaxPeriod.lastQuarter, 'Trim. dernier'),
              _periodChip(_TaxPeriod.year, 'Année'),
              _periodChip(_TaxPeriod.all, 'Tout'),
              OutlinedButton.icon(
                onPressed: _pickCustomRange,
                icon: const Icon(Icons.date_range, size: 16, color: AppTheme.emeraldGreen),
                label: Text(
                  _period == _TaxPeriod.custom && _customRange != null
                      ? '${_fmtDate(_customRange!.start)} – ${_fmtDate(_customRange!.end)}'
                      : 'Plage personnalisée',
                  style: TextStyle(
                    color: _period == _TaxPeriod.custom ? AppTheme.emeraldGreen : Colors.white70,
                    fontSize: 12.5,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                    color: _period == _TaxPeriod.custom ? AppTheme.emeraldGreen : Colors.white24,
                  ),
                ),
              ),
              if (_supportsAnchorStep)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.chevron_left, color: Colors.white70),
                        onPressed: () => _stepAnchor(-1),
                        tooltip: 'Période précédente',
                      ),
                      Text(
                        periodLabel,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.chevron_right, color: Colors.white70),
                        onPressed: () => _stepAnchor(1),
                        tooltip: 'Période suivante',
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: isMobile ? double.infinity : 360,
                child: DropdownButtonFormField<RestaurantTaxRegime>(
                  initialValue: _regime,
                  isExpanded: true,
                  dropdownColor: AppTheme.darkBackground,
                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                  decoration: const InputDecoration(
                    labelText: 'Mon régime fiscal',
                    labelStyle: TextStyle(color: Colors.white54),
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: AppTheme.emeraldGreen)),
                  ),
                  items: RestaurantTaxRegime.values
                      .map(
                        (r) => DropdownMenuItem<RestaurantTaxRegime>(
                          value: r,
                          child: Text(r.labelFr, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _regime = val);
                  },
                ),
              ),
              SizedBox(
                width: isMobile ? double.infinity : 340,
                child: DropdownButtonFormField<TaxTerritory>(
                  initialValue: _territory,
                  isExpanded: true,
                  dropdownColor: AppTheme.darkBackground,
                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                  decoration: const InputDecoration(
                    labelText: 'Territoire',
                    labelStyle: TextStyle(color: Colors.white54),
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: AppTheme.emeraldGreen)),
                  ),
                  items: _geoTerritories
                      .map(
                        (t) => DropdownMenuItem<TaxTerritory>(
                          value: t,
                          child: Text(t.labelFr, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _territory = val);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 20,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (_regime.isMicro)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      value: _includeVersementLiberatoire,
                      activeThumbColor: AppTheme.emeraldGreen,
                      activeTrackColor: AppTheme.emeraldGreen.withValues(alpha: 0.5),
                      onChanged: (val) => setState(() => _includeVersementLiberatoire = val),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'Versement libératoire de l\'IR',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              if (_regime.isVatLiable && !_territory.isVatExempt)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      value: _platformChargesVat,
                      activeThumbColor: AppTheme.emeraldGreen,
                      activeTrackColor: AppTheme.emeraldGreen.withValues(alpha: 0.5),
                      onChanged: (val) => setState(() => _platformChargesVat = val),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'OpenFood facture avec TVA (TVA déductible sur commission)',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Switch(
                    value: _includeInProgress,
                    activeThumbColor: AppTheme.emeraldGreen,
                    activeTrackColor: AppTheme.emeraldGreen.withValues(alpha: 0.5),
                    onChanged: (val) => setState(() => _includeInProgress = val),
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'Inclure commandes en cours (statuts 1–2)',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _periodChip(_TaxPeriod period, String label) {
    final selected = _period == period;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppTheme.emeraldGreen.withValues(alpha: 0.25),
      backgroundColor: Colors.white10,
      labelStyle: TextStyle(
        color: selected ? AppTheme.emeraldGreen : Colors.white70,
        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
        fontSize: 12.5,
      ),
      side: BorderSide(color: selected ? AppTheme.emeraldGreen : Colors.white24),
      onSelected: (_) => setState(() => _period = period),
    );
  }

  Widget _buildPedagogicalBanner(RestaurantTaxSummary summary) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.emeraldGreen.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.emeraldGreen.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lightbulb_outline, color: AppTheme.emeraldGreen, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'À retenir pour votre déclaration : déclarez 100 % du prix des plats (avant commission OpenFood)',
                  style: TextStyle(color: AppTheme.emeraldGreen, fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 4),
                Text(
                  'Votre chiffre d\'affaires imposable correspond au total des plats vendus après remise client (${_fmtEuro(summary.taxableSalesTtc)} TTC), '
                  'et non au seul montant viré sur votre compte bancaire via Stripe (${_fmtEuro(summary.netTransferredStripe)}). '
                  'La commission OpenFood (${_fmtEuro(summary.commissionTtc)}) est une charge professionnelle déductible'
                  '${_regime.isVatLiable && !_territory.isVatExempt && _platformChargesVat ? " dont la TVA (${_fmtEuro(summary.deductibleCommissionVat)}) est récupérable." : "."}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVatAndChargesSection(RestaurantTaxSummary summary, bool vatActive, bool isMobile) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassContainer(
          padding: EdgeInsets.all(isMobile ? 14 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Ventilation du Chiffre d\'Affaires par taux de TVA',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 12),
              if (summary.vatBreakdown.isEmpty)
                const Text('Aucune commande éligible sur cette période.', style: TextStyle(color: Colors.white54))
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowColor: WidgetStateProperty.all(Colors.white.withValues(alpha: 0.05)),
                    columns: const [
                      DataColumn(label: Text('Taux TVA', style: TextStyle(color: Colors.white70))),
                      DataColumn(numeric: true, label: Text('Articles', style: TextStyle(color: Colors.white70))),
                      DataColumn(numeric: true, label: Text('Base HT à reporter (€)', style: TextStyle(color: AppTheme.emeraldGreen))),
                      DataColumn(numeric: true, label: Text('TVA Collectée (€)', style: TextStyle(color: Colors.lightBlueAccent))),
                      DataColumn(numeric: true, label: Text('Total TTC (€)', style: TextStyle(color: Colors.white))),
                    ],
                    rows: [
                      ...summary.vatBreakdown.map(
                        (row) => DataRow(cells: [
                          DataCell(Text(_fmtPct(row.vatRate), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                          DataCell(Text('${row.itemsCount}', style: const TextStyle(color: Colors.white70))),
                          DataCell(
                            InkWell(
                              onTap: () => _copyAmount(row.baseHt, 'Base HT (${_fmtPct(row.vatRate)})'),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_fmtEuro(row.baseHt), style: const TextStyle(color: AppTheme.emeraldGreen)),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.copy, size: 12, color: AppTheme.emeraldGreen),
                                ],
                              ),
                            ),
                          ),
                          DataCell(
                            InkWell(
                              onTap: () => _copyAmount(row.vatAmount, 'TVA (${_fmtPct(row.vatRate)})'),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_fmtEuro(row.vatAmount), style: const TextStyle(color: Colors.lightBlueAccent)),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.copy, size: 12, color: Colors.lightBlueAccent),
                                ],
                              ),
                            ),
                          ),
                          DataCell(Text(_fmtEuro(row.totalTtc), style: const TextStyle(color: Colors.white))),
                        ]),
                      ),
                      DataRow(
                        color: WidgetStateProperty.all(AppTheme.emeraldGreen.withValues(alpha: 0.12)),
                        cells: [
                          const DataCell(Text('TOTAL À DÉCLARER', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                          const DataCell(Text('—', style: TextStyle(color: Colors.white54))),
                          DataCell(Text(_fmtEuro(summary.taxableSalesHt), style: const TextStyle(color: AppTheme.emeraldGreen, fontWeight: FontWeight.bold))),
                          DataCell(Text(_fmtEuro(summary.collectedVatTotal), style: const TextStyle(color: Colors.lightBlueAccent, fontWeight: FontWeight.bold))),
                          DataCell(Text(_fmtEuro(summary.taxableSalesTtc), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        GlassContainer(
          padding: EdgeInsets.all(isMobile ? 14 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Charges OpenFood & Récapitulatif net',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 12),
              _reconciliationRow('Ventes brutes plats TTC', _fmtEuro(summary.foodGrossTtc), Colors.white),
              if (summary.discountTotal > 0)
                _reconciliationRow('Remises codes promo déduites', '- ${_fmtEuro(summary.discountTotal)}', Colors.amberAccent),
              if (summary.restaurantDeliveryTtc > 0)
                _reconciliationRow('Frais de livraison reversés au restaurant', '+ ${_fmtEuro(summary.restaurantDeliveryTtc)}', Colors.white70),
              _reconciliationRow('Commission OpenFood TTC (charge professionnelle)', '- ${_fmtEuro(summary.commissionTtc)}', Colors.orangeAccent),
              if (vatActive) ...[
                _reconciliationRow('• Commission OpenFood HT', _fmtEuro(summary.commissionHt), Colors.white70),
                _reconciliationRow('• TVA déductible sur commission OpenFood', _fmtEuro(summary.deductibleCommissionVat), Colors.lightBlueAccent),
                const Divider(color: Colors.white12, height: 18),
                _reconciliationRow(
                  summary.netVatDue < 0 ? 'Crédit de TVA estimé' : 'Solde TVA nette estimé à reverser (Collectée - Déductible)',
                  _fmtEuro(summary.netVatDue.abs()),
                  summary.netVatDue < 0 ? Colors.tealAccent : Colors.purpleAccent,
                ),
              ] else if (_regime.isMicro) ...[
                const Divider(color: Colors.white12, height: 18),
                _reconciliationRow(
                  'Cotisations URSSAF estimées (${_fmtPct(_regime.urssafRatePercent)})',
                  _fmtEuro(summary.estimatedUrssaf),
                  Colors.orangeAccent,
                ),
                if (summary.estimatedVersementLiberatoire > 0)
                  _reconciliationRow(
                    'Versement libératoire IR estimé (${_fmtPct(_regime.versementLiberatoirePercent)})',
                    _fmtEuro(summary.estimatedVersementLiberatoire),
                    Colors.orangeAccent,
                  ),
                _reconciliationRow(
                  'Total estimé URSSAF + IR',
                  _fmtEuro(summary.totalEstimatedMicroTaxes),
                  Colors.purpleAccent,
                ),
              ],
              const Divider(color: Colors.white12, height: 18),
              _reconciliationRow('Total net viré sur votre compte Stripe', _fmtEuro(summary.netTransferredStripe), AppTheme.emeraldGreen),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGuideSection(RestaurantTaxSummary summary, String periodLabel, bool vatActive, bool isMobile) {
    return GlassContainer(
      padding: EdgeInsets.all(isMobile ? 14 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.menu_book_outlined, color: AppTheme.emeraldGreen, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Guide pas-à-pas • ${_regime.labelFr}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_regime.isMicro) ...[
            _guideStep(
              step: '1',
              title: 'Connectez-vous sur autoentrepreneur.urssaf.fr',
              description:
                  'Allez dans "Déclarer et payer" pour la période $periodLabel. '
                  'Saisissez le chiffre d\'affaires brut avant commission OpenFood : ${_fmtEuro(summary.taxableSalesTtc)} '
                  '(et non le virement Stripe de ${_fmtEuro(summary.netTransferredStripe)}).',
              copyAmount: summary.taxableSalesTtc,
              copyLabel: 'CA Micro-entreprise',
            ),
            _guideStep(
              step: '2',
              title: 'Vérifiez vos cotisations sociales URSSAF',
              description:
                  'Au taux de ${_fmtPct(_regime.urssafRatePercent)}, vos cotisations estimées s\'élèvent à ${_fmtEuro(summary.estimatedUrssaf)}'
                  '${summary.estimatedVersementLiberatoire > 0 ? ", plus ${_fmtEuro(summary.estimatedVersementLiberatoire)} au titre du versement libératoire de l'IR (total ${_fmtEuro(summary.totalEstimatedMicroTaxes)})." : "."}',
              copyAmount: summary.totalEstimatedMicroTaxes,
              copyLabel: 'Total URSSAF estimé',
            ),
            _guideStep(
              step: '3',
              title: 'Conservez vos justificatifs OpenFood',
              description:
                  'Téléchargez le "Journal Ventes CSV" en haut de cette page pour justifier l\'écart entre votre CA déclaré et les virements Stripe reçus.',
            ),
          ] else if (!vatActive) ...[
            _guideStep(
              step: '1',
              title: 'Franchise en base de TVA (Art. 293 B du CGI) ou territoire exonéré',
              description:
                  'Vous ne facturez pas de TVA et n\'avez pas de déclaration CA3 à déposer tant que vous restez sous les seuils légaux.',
            ),
            _guideStep(
              step: '2',
              title: 'Chiffre d\'affaires comptable à retenir pour $periodLabel',
              description:
                  'Votre comptabilité doit enregistrer ${_fmtEuro(summary.taxableSalesTtc)} en recettes brutes et ${_fmtEuro(summary.commissionTtc)} en charges externes (commissions OpenFood).',
              copyAmount: summary.taxableSalesTtc,
              copyLabel: 'CA période',
            ),
          ] else ...[
            _guideStep(
              step: '1',
              title: 'Reporter vos bases HT par taux sur impots.gouv.fr (CA3 / CA12)',
              description:
                  'Dans la section "Opérations imposables", reportez les bases HT ventilées par taux (${summary.vatBreakdown.map((r) => "${_fmtPct(r.vatRate)} : ${_fmtEuro(r.baseHt)}").join(" • ")}) '
                  'soit ${_fmtEuro(summary.taxableSalesHt)} HT au total pour $periodLabel.',
              copyAmount: summary.taxableSalesHt,
              copyLabel: 'Total Base HT',
            ),
            _guideStep(
              step: '2',
              title: 'Vérifier la TVA collectée sur vos ventes',
              description:
                  'Le total de TVA brute collectée sur vos plats est de ${_fmtEuro(summary.collectedVatTotal)}.',
              copyAmount: summary.collectedVatTotal,
              copyLabel: 'TVA Collectée',
            ),
            _guideStep(
              step: '3',
              title: 'Déduire la TVA figurant sur les factures OpenFood',
              description: _platformChargesVat
                  ? 'Si OpenFood vous facture sa commission (${_fmtEuro(summary.commissionTtc)} TTC) avec TVA (${_fmtPct(_territory.standardVatRate)}), '
                      'ajoutez ${_fmtEuro(summary.deductibleCommissionVat)} dans la case "TVA déductible sur autres biens et services" (avec vos autres factures fournisseurs). '
                      'Le solde net estimé sur le périmètre OpenFood ressort à ${_fmtEuro(summary.netVatDue.abs())} ${summary.netVatDue < 0 ? "(crédit de TVA)" : "(à payer)"}.'
                  : 'Option "OpenFood facture avec TVA" désactivée : 0,00 € de TVA déductible retenu sur la commission.',
              copyAmount: _platformChargesVat ? summary.deductibleCommissionVat : null,
              copyLabel: 'TVA Déductible OpenFood',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildJournalSection(RestaurantTaxSummary summary) {
    if (summary.orderLines.isEmpty) {
      return const GlassContainer(
        padding: EdgeInsets.all(24),
        child: Center(
          child: Text('Aucune vente enregistrée sur cette période.', style: TextStyle(color: Colors.white54)),
        ),
      );
    }

    return GlassContainer(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (summary.orderLines.length > 200)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Affichage limité aux 200 commandes les plus récentes sur ${summary.orderLines.length} (exportez le "Journal Ventes CSV" pour tout voir).',
                style: const TextStyle(color: Colors.amberAccent, fontSize: 12),
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(Colors.white.withValues(alpha: 0.05)),
              columns: const [
                DataColumn(label: Text('Date', style: TextStyle(color: Colors.white70))),
                DataColumn(label: Text('N° Cmd', style: TextStyle(color: Colors.white70))),
                DataColumn(numeric: true, label: Text('Brut Plats', style: TextStyle(color: Colors.white70))),
                DataColumn(numeric: true, label: Text('Remise', style: TextStyle(color: Colors.amberAccent))),
                DataColumn(numeric: true, label: Text('Net Plats TTC', style: TextStyle(color: Colors.white))),
                DataColumn(numeric: true, label: Text('Base HT', style: TextStyle(color: AppTheme.emeraldGreen))),
                DataColumn(numeric: true, label: Text('TVA', style: TextStyle(color: Colors.lightBlueAccent))),
                DataColumn(numeric: true, label: Text('Comm. OpenFood', style: TextStyle(color: Colors.orangeAccent))),
                DataColumn(numeric: true, label: Text('Net Stripe', style: TextStyle(color: AppTheme.emeraldGreen))),
              ],
              rows: summary.orderLines.take(200).map((line) {
                final shortId = line.order.id.length > 6
                    ? line.order.id.substring(0, 6).toUpperCase()
                    : line.order.id.toUpperCase();
                return DataRow(cells: [
                  DataCell(Text(_fmtDateTime(line.effectiveDate), style: const TextStyle(color: Colors.white70, fontSize: 12))),
                  DataCell(Text('#$shortId', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
                  DataCell(Text(_fmtEuro(line.foodGrossTtc), style: const TextStyle(color: Colors.white70))),
                  DataCell(Text(_fmtEuro(line.discountAmount), style: const TextStyle(color: Colors.amberAccent))),
                  DataCell(Text(_fmtEuro(line.foodNetTtc), style: const TextStyle(color: Colors.white))),
                  DataCell(Text(_fmtEuro(line.foodNetHt), style: const TextStyle(color: AppTheme.emeraldGreen))),
                  DataCell(Text(_fmtEuro(line.foodVatAmount), style: const TextStyle(color: Colors.lightBlueAccent))),
                  DataCell(Text(_fmtEuro(line.commissionTtc), style: const TextStyle(color: Colors.orangeAccent))),
                  DataCell(Text(_fmtEuro(line.restaurantTransferAmount), style: const TextStyle(color: AppTheme.emeraldGreen, fontWeight: FontWeight.bold))),
                ]);
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiGrid({required bool isMobile, required List<_TaxKpiCardData> cards}) {
    if (isMobile) {
      return Column(
        children: cards
            .map((c) => Padding(padding: const EdgeInsets.only(bottom: 10), child: _buildKpiCard(c)))
            .toList(),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: cards
          .map(
            (c) => Expanded(
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: _buildKpiCard(c)),
            ),
          )
          .toList(),
    );
  }

  Widget _buildKpiCard(_TaxKpiCardData card) {
    return GlassContainer(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(card.icon, color: card.color, size: 22),
              if (card.copyValue != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'Copier ${card.copyLabel ?? ""}',
                  icon: const Icon(Icons.copy, size: 15, color: Colors.white54),
                  onPressed: () => _copyAmount(card.copyValue!, card.copyLabel ?? card.title),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(card.title, style: const TextStyle(color: Colors.white60, fontSize: 12)),
          const SizedBox(height: 4),
          Text(
            card.value,
            style: TextStyle(color: card.color, fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(card.subtitle, style: const TextStyle(color: Colors.white54, fontSize: 11.5)),
        ],
      ),
    );
  }

  Widget _subTabButton({
    required bool selected,
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      avatar: Icon(icon, size: 16, color: selected ? AppTheme.emeraldGreen : Colors.white60),
      label: Text(label),
      selected: selected,
      selectedColor: AppTheme.emeraldGreen.withValues(alpha: 0.25),
      backgroundColor: Colors.white.withValues(alpha: 0.05),
      labelStyle: TextStyle(
        color: selected ? Colors.white : Colors.white70,
        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
        fontSize: 13,
      ),
      side: BorderSide(color: selected ? AppTheme.emeraldGreen : Colors.white24),
      onSelected: (_) => onTap(),
    );
  }

  Widget _reconciliationRow(String label, String amount, Color amountColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13))),
          Text(amount, style: TextStyle(color: amountColor, fontWeight: FontWeight.bold, fontSize: 13.5)),
        ],
      ),
    );
  }

  Widget _guideStep({
    required String step,
    required String title,
    required String description,
    double? copyAmount,
    String? copyLabel,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: AppTheme.emeraldGreen.withValues(alpha: 0.2),
            child: Text(step, style: const TextStyle(color: AppTheme.emeraldGreen, fontWeight: FontWeight.bold, fontSize: 12)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5)),
                const SizedBox(height: 4),
                Text(description, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              ],
            ),
          ),
          if (copyAmount != null)
            IconButton(
              icon: const Icon(Icons.copy, size: 16, color: AppTheme.emeraldGreen),
              tooltip: 'Copier ${copyLabel ?? ""}',
              onPressed: () => _copyAmount(copyAmount, copyLabel ?? title),
            ),
        ],
      ),
    );
  }

  Widget _buildDisclaimerFooter() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white10),
      ),
      child: const Text(
        'Aide préparatoire calculée à partir des commandes OpenFood et des taux de TVA configurés sur vos plats. '
        'Ces montants indicatifs ne remplacent pas la validation de votre expert-comptable ou des services fiscaux.',
        style: TextStyle(color: Colors.white54, fontSize: 11.5),
      ),
    );
  }
}

class _TaxKpiCardData {
  final String title;
  final String value;
  final String subtitle;
  final Color color;
  final IconData icon;
  final double? copyValue;
  final String? copyLabel;

  const _TaxKpiCardData({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.color,
    required this.icon,
    this.copyValue,
    this.copyLabel,
  });
}
