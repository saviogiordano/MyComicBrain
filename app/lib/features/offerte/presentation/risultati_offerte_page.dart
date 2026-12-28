import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mycomicbrain/core/design_system/design_system.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/domain/offerte/risultati_fonte.dart';
import 'package:mycomicbrain/features/offerte/application/offerte_providers.dart';
import 'package:mycomicbrain/features/offerte/presentation/condizioni_offerte_sheet.dart';
import 'package:mycomicbrain/features/offerte/presentation/form_offerte.dart';
import 'package:mycomicbrain/features/offerte/presentation/riquadro_fonte.dart';

/// I risultati di una ricerca di Offerte (§37.5), da qualunque ingresso: un
/// riquadro per fonte, mai mescolati fra loro.
class RisultatiOffertePage extends ConsumerStatefulWidget {
  const RisultatiOffertePage({required this.iniziale, super.key});

  final FumettoCercato iniziale;

  @override
  ConsumerState<RisultatiOffertePage> createState() =>
      _RisultatiOffertePageState();
}

class _RisultatiOffertePageState extends ConsumerState<RisultatiOffertePage> {
  late FumettoCercato _cercato = widget.iniziale;
  FiltriOfferte _filtri = const FiltriOfferte();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_chiediCondizioni());
    });
  }

  /// Ogni tentativo di cercare ripropone il foglio, finché non si accetta.
  /// Con l'accettazione i riquadri compaiono e la ricerca parte da sola.
  Future<void> _chiediCondizioni() async {
    if (ref.read(condizioniOfferteProvider) != null) return;
    await mostraCondizioniOfferte(context, perCercare: true);
  }

  void _aggiorna() {
    if (ref.read(condizioniOfferteProvider) == null) {
      unawaited(_chiediCondizioni());
      return;
    }
    for (final client in ref.read(fontiOfferteProvider)) {
      ref.invalidate(
        rispostaFonteProvider((cercato: _cercato, fonte: client.fonte)),
      );
    }
  }

  Future<void> _modifica() async {
    final dati = await showModalBottomSheet<DatiRicerca>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surfaceRaised,
      builder: (context) => _ModificaRicercaSheet(cercato: _cercato),
    );
    if (dati == null || !mounted) return;
    setState(() {
      _cercato = _cercato.modificato(
        titolo: dati.titolo,
        numero: dati.numero,
        lingua: dati.lingua,
      );
      _filtri = const FiltriOfferte();
    });
    await _chiediCondizioni();
  }

  void _filtra({bool? soloUe, bool? soloSpedizioneNota}) => setState(
    () => _filtri = FiltriOfferte(
      soloUe: soloUe ?? _filtri.soloUe,
      soloSpedizioneNota: soloSpedizioneNota ?? _filtri.soloSpedizioneNota,
      stato: _filtri.stato,
    ),
  );

  /// Nuovo e Usato si escludono; toccare quello attivo lo spegne.
  void _filtraStato(StatoArticolo stato) => setState(
    () => _filtri = FiltriOfferte(
      soloUe: _filtri.soloUe,
      soloSpedizioneNota: _filtri.soloSpedizioneNota,
      stato: _filtri.stato == stato ? null : stato,
    ),
  );

  Future<void> _apri(Annuncio annuncio) async {
    final aperto = await ref.read(apriSitoProvider)(annuncio.link);
    if (aperto || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Non riesco ad aprire ${annuncio.fonte.nome}.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fonti = ref.watch(fontiOfferteProvider);
    final accettate = ref.watch(condizioniOfferteProvider) != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Offerte'),
        actions: [
          TextButton(onPressed: _aggiorna, child: const Text('Aggiorna')),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            _Intestazione(
              cercato: _cercato,
              onModifica: () => unawaited(_modifica()),
            ),
            const SizedBox(height: AppSpacing.sm),
            if (!accettate)
              _CondizioniMancanti(
                onRivedi: () => unawaited(_chiediCondizioni()),
              )
            else ...[
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  AppChip(
                    label: 'Venditori UE',
                    selected: _filtri.soloUe,
                    onTap: () => _filtra(soloUe: !_filtri.soloUe),
                  ),
                  AppChip(
                    label: 'Spedizione nota',
                    selected: _filtri.soloSpedizioneNota,
                    onTap: () => _filtra(
                      soloSpedizioneNota: !_filtri.soloSpedizioneNota,
                    ),
                  ),
                  AppChip(
                    label: 'Nuovo',
                    selected: _filtri.stato == StatoArticolo.nuovo,
                    onTap: () => _filtraStato(StatoArticolo.nuovo),
                  ),
                  AppChip(
                    label: 'Usato',
                    selected: _filtri.stato == StatoArticolo.usato,
                    onTap: () => _filtraStato(StatoArticolo.usato),
                  ),
                ],
              ),
              for (final client in fonti) ...[
                const SizedBox(height: AppSpacing.md),
                RiquadroFonte(
                  // Una ricerca nuova richiude il riquadro.
                  key: ValueKey((client.fonte, _cercato)),
                  fonte: client.fonte,
                  cercato: _cercato,
                  filtri: _filtri,
                  onApri: (annuncio) => unawaited(_apri(annuncio)),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Text(
                '"La migliore" vale fra gli annunci letti ora, spedizione '
                "inclusa. L'acquisto avviene sul sito.",
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Al posto dei riquadri quando le condizioni non sono accettate.
class _CondizioniMancanti extends StatelessWidget {
  const _CondizioniMancanti({required this.onRivedi});

  final VoidCallback onRivedi;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Per cercare Offerte serve accettare le condizioni.',
            style: AppTypography.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton(
            onPressed: onRivedi,
            child: const Text('Rivedi le condizioni'),
          ),
        ],
      ),
    );
  }
}

class _Intestazione extends StatelessWidget {
  const _Intestazione({required this.cercato, required this.onModifica});

  final FumettoCercato cercato;
  final VoidCallback onModifica;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                cercato.testoEbay,
                style: AppTypography.titleLarge.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                cercato.lingua?.etichetta ?? 'Qualsiasi lingua',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: onModifica,
          child: const Text('Modifica ricerca'),
        ),
      ],
    );
  }
}

class _ModificaRicercaSheet extends StatelessWidget {
  const _ModificaRicercaSheet({required this.cercato});

  final FumettoCercato cercato;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Modifica ricerca',
            style: AppTypography.titleMedium.copyWith(
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'Vale solo per questa ricerca, non cambia la tua collezione.',
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FormOfferte(
            pulsante: 'Cerca',
            iniziale: cercato,
            onCerca: (dati) => Navigator.of(context).pop(dati),
          ),
        ],
      ),
    );
  }
}
