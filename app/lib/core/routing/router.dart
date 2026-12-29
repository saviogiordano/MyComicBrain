import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mycomicbrain/core/auth/session_controller.dart';
import 'package:mycomicbrain/core/config/funzionalita.dart';
import 'package:mycomicbrain/core/data/providers.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/routing/app_bottom_nav.dart';
import 'package:mycomicbrain/features/collezione/presentation/collezione_page.dart';
import 'package:mycomicbrain/features/dashboard/presentation/dashboard_page.dart';
import 'package:mycomicbrain/features/duplicati/presentation/duplicati_page.dart';
import 'package:mycomicbrain/features/identificazione/presentation/conferma_candidato_page.dart';
import 'package:mycomicbrain/features/identificazione/presentation/inserisci_manualmente_page.dart';
import 'package:mycomicbrain/features/importazione/presentation/importazione_page.dart';
import 'package:mycomicbrain/features/impostazioni/presentation/elimina_account_page.dart';
import 'package:mycomicbrain/features/impostazioni/presentation/impostazioni_page.dart';
import 'package:mycomicbrain/features/login/presentation/accedi_page.dart';
import 'package:mycomicbrain/features/login/presentation/benvenuto_page.dart';
import 'package:mycomicbrain/features/offerte/presentation/offerte_preferite_page.dart';
import 'package:mycomicbrain/features/offerte/presentation/risultati_offerte_page.dart';
import 'package:mycomicbrain/features/ricerca/presentation/ricerca_page.dart';
import 'package:mycomicbrain/features/scansione/presentation/revisione_page.dart';
import 'package:mycomicbrain/features/scansione/presentation/riepilogo_page.dart';
import 'package:mycomicbrain/features/scansione/presentation/scansione_page.dart';
import 'package:mycomicbrain/features/scheda/presentation/modifica_scheda_page.dart';
import 'package:mycomicbrain/features/scheda/presentation/scheda_page.dart';
import 'package:mycomicbrain/features/serie/presentation/serie_dettaglio_page.dart';
import 'package:mycomicbrain/features/serie/presentation/serie_page.dart';
import 'package:mycomicbrain/features/sincronizzazione/presentation/primo_download_page.dart';
import 'package:mycomicbrain/features/statistiche/presentation/statistiche_page.dart';
import 'package:mycomicbrain/features/tutorial/presentation/primo_momento.dart';

/// Notifica il router quando la sessione cambia ([sessionControllerProvider],
/// #171) o quando la Replica del Profilo risulta scaricata (#217),
/// così `redirect` viene rivalutato senza dover ricreare il [GoRouter] (che
/// perderebbe la sua history interna).
class _SessionRefresh extends ChangeNotifier {
  _SessionRefresh(Ref ref) {
    ref
      ..listen(sessionControllerProvider, (_, _) => notifyListeners())
      ..listen(_replicaScaricataProvider, (_, _) => notifyListeners());
  }
}

/// Se la Replica del Profilo autenticato è già stata scaricata; `null`
/// finché il motore di Sincronizzazione non lo sa, o senza Profilo.
final _replicaScaricataProvider = Provider<bool?>(
  (ref) => ref.watch(
    statoSincronizzazioneProvider.select(
      (stato) => stato.valueOrNull?.replicaScaricata,
    ),
  ),
);

String? _redirectAccount(Ref ref, GoRouterState state) => redirectAccount(
  ref.read(sessionControllerProvider),
  replicaScaricata: ref.read(_replicaScaricataProvider),
  posizione: state.matchedLocation,
  cloudAbilitato: ref.read(cloudAbilitatoProvider),
);

/// Gate del login reale (#171): fuori dall'app solo benvenuto e accesso,
/// un Profilo con dati in Modalità locale ancora da importare solo il
/// prompt di importazione (#173), uno senza Replica locale solo il primo
/// download (#217: con una Replica l'app si apre anche senza rete);
/// dentro, `/accedi` resta raggiungibile in Modalità locale (da
/// Impostazioni) ma non con un Profilo già autenticato. [replicaScaricata]
/// è null finché non si sa.
///
/// Senza cloud ([cloudAbilitato] falso) esistono solo il benvenuto e
/// l'app: si entra appena superato il benvenuto, anche su un device dove
/// la Modalità locale risulta esaurita, e le schermate di account,
/// importazione e Sincronizzazione non sono raggiungibili.
@visibleForTesting
String? redirectAccount(
  SessionState sessione, {
  required bool? replicaScaricata,
  required String posizione,
  bool cloudAbilitato = true,
}) {
  if (!cloudAbilitato) {
    if (!sessione.benvenutoSuperato) {
      return posizione == '/benvenuto' ? null : '/benvenuto';
    }
    return _soloCloud.contains(posizione) ? '/dashboard' : null;
  }
  final suBenvenuto = posizione == '/benvenuto';
  final suAccedi = posizione == '/accedi';
  final suPrimoDownload = posizione == '/primo-download';
  final suImportazione = posizione == '/importazione';
  if (sessione.ingresso == Ingresso.importazione) {
    return suImportazione ? null : '/importazione';
  }
  if (sessione.ingresso != Ingresso.app) {
    return suBenvenuto || suAccedi ? null : '/benvenuto';
  }
  if (sessione.profilo != null && replicaScaricata != true) {
    return suPrimoDownload ? null : '/primo-download';
  }
  if (suBenvenuto ||
      suPrimoDownload ||
      suImportazione ||
      (suAccedi && sessione.profilo != null)) {
    return '/dashboard';
  }
  return null;
}

/// Le schermate che esistono solo con il cloud.
const _soloCloud = {
  '/benvenuto',
  '/accedi',
  '/primo-download',
  '/importazione',
  '/account/elimina',
};

/// Router unico dell'app. Costruito come provider così la gate di sessione
/// (Login → shell) è gestita con Riverpod invece che con stato locale.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _SessionRefresh(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/benvenuto',
    refreshListenable: refresh,
    redirect: (context, state) => _redirectAccount(ref, state),
    routes: [
      GoRoute(
        path: '/primo-download',
        builder: (context, state) => const PrimoDownloadPage(),
      ),
      GoRoute(
        path: '/importazione',
        builder: (context, state) => const ImportazionePage(),
      ),
      GoRoute(
        path: '/benvenuto',
        builder: (context, state) => const BenvenutoPage(),
      ),
      GoRoute(
        path: '/accedi',
        builder: (context, state) => AccediPage(
          modo: state.uri.queryParameters['modo'] == 'accedi'
              ? ModoAccesso.accedi
              : ModoAccesso.registrati,
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard',
                builder: (context, state) => const DashboardPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              // `extra: true` porta l'intento esplicito del KPI "aggiunti
              // nel mese corrente" della Dashboard (§9, deciso su #91) — la
              // Collezione si apre pre-filtrata solo in quel caso.
              GoRoute(
                path: '/collezione',
                builder: (context, state) => CollezionePage(
                  soloAggiuntiMeseCorrente: state.extra == true,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/scansione',
                builder: (context, state) => const ScansionePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/ricerca',
                builder: (context, state) => const RicercaPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              // Sostituisce Statistiche nella bottom bar (requisito 12,
              // deciso su #100): Statistiche resta raggiungibile come rotta
              // standalone finché non si decide dove riposizionarla nella UI.
              GoRoute(
                path: '/impostazioni',
                builder: (context, state) => const ImpostazioniPage(),
              ),
            ],
          ),
        ],
      ),
      // Punto di accesso unico a un'Edizione (§8, deciso su #63,
      // implementato su #69) — il placeholder precedente non leggeva
      // nemmeno l'id.
      GoRoute(
        path: '/scheda/:id',
        builder: (context, state) =>
            SchedaPage(edizioneId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/scheda/:id/modifica',
        builder: (context, state) => ModificaSchedaPage(
          edizioneId: state.pathParameters['id']!,
        ),
      ),
      // Schermate di revisione e riepilogo del batch (R-A/S-B, decise su
      // #20, implementate su #24). Lo scanner (#23) ci naviga passando lo
      // stato del batch come `extra`.
      GoRoute(
        path: '/scansione/revisione',
        builder: (context, state) =>
            RevisionePage(percorsiGrezzi: state.extra! as List<String>),
      ),
      GoRoute(
        path: '/scansione/riepilogo',
        builder: (context, state) =>
            RiepilogoPage(scansioni: state.extra! as List<XFile>),
      ),
      // Riapertura del riepilogo per un batch lasciato a metà (Dashboard,
      // segnalato da utente): il riepilogo non persisteva la lista del
      // batch da nessuna parte raggiungibile una volta uscita dallo stack di
      // navigazione, quindi non c'era modo di tornarci dopo "Vai alla
      // Dashboard"/back fisico verso un'altra tab. Stesso schermo di
      // `/scansione/riepilogo`, ricostruito da `scansioniNonConfermateProvider`
      // invece che dal batch appena scansionato — vedi `RiepilogoPage.ripresa`.
      GoRoute(
        path: '/scansione/riepilogo/ripresa',
        builder: (context, state) => RiepilogoPage(
          scansioni: state.extra! as List<XFile>,
          ripresa: true,
        ),
      ),
      // Schermo "Possibile corrispondenza" (§6.3, deciso su #54, implementato
      // su #59): raggiunto dal riepilogo per una Scansione la cui Analisi
      // Copertina è completata.
      GoRoute(
        path: '/scansione/conferma-candidato',
        builder: (context, state) =>
            ConfermaCandidatoPage(scansioneId: state.extra! as String),
      ),
      // Schermo "Inserisci manualmente" (§6.3, deciso su #61, implementato
      // su #62): raggiunto da ConfermaCandidatoPage quando nessun Candidato
      // combacia.
      GoRoute(
        path: '/scansione/inserisci-manualmente',
        builder: (context, state) =>
            InserisciManualmentePage(scansioneId: state.extra! as String),
      ),
      GoRoute(
        path: '/serie',
        builder: (context, state) => const SeriePage(),
      ),
      // Dettaglio di una Serie (§11, deciso su #97/#99) — sostituisce lo
      // stub condiviso con `/serie`.
      GoRoute(
        path: '/serie/:id',
        builder: (context, state) => SerieDettaglioPage(
          serieId: state.pathParameters['id']!,
        ),
      ),
      // Risultati della ricerca di Offerte (§37.5), unici per tutti gli
      // ingressi di §37.2.
      GoRoute(
        path: '/offerte',
        builder: (context, state) =>
            RisultatiOffertePage(iniziale: state.extra! as FumettoCercato),
      ),
      // Le Offerte preferite (§37.7), dalla sezione "Offerte" di Cerca.
      GoRoute(
        path: '/offerte-preferite',
        builder: (context, state) => const OffertePreferitePage(),
      ),
      // Eliminazione dell'account (#172), da Impostazioni → Account.
      GoRoute(
        path: '/account/elimina',
        builder: (context, state) => const EliminaAccountPage(),
      ),
      GoRoute(
        path: '/duplicati',
        builder: (context, state) => const DuplicatiPage(),
      ),
      // Rotta standalone: non più nella bottom bar dopo lo scambio con
      // Impostazioni (requisito 12, deciso su #100) — resta raggiungibile
      // finché non si decide un nuovo punto di ingresso in UI.
      GoRoute(
        path: '/statistiche',
        builder: (context, state) => const StatistichePage(),
      ),
    ],
  );
});

class AppShell extends StatelessWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Scaffold(
          body: navigationShell,
          bottomNavigationBar: AppBottomNav(
            currentIndex: navigationShell.currentIndex,
            onDestinationSelected: navigationShell.goBranch,
          ),
        ),
        PrimoMomentoTutorial(navigationShell: navigationShell),
      ],
    );
  }
}
