import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const versao = '1.0';
const politica = 'Política de privacidade e termos de uso (versão $versao)\n\n'
    'Este app guarda, somente neste aparelho, o seu nome, loja e localização, e o nome, telefone, data de retorno e observação dos clientes.\n\n'
    'Você deve pedir autorização ao cliente, usar o contato só para o retorno e apagar quando ele pedir, conforme a LGPD (Lei 13.709/2018).\n\n'
    'Não anote CPF nem dados sensíveis, como saúde, religião, origem racial ou opinião política.\n\n'
    'Desinstalar o app apaga os dados.';

void main() => runApp(MaterialApp(
      title: 'Retorno de clientes',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0B6B4F)),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('pt', 'BR')],
      home: const App(),
    ));

String iso(DateTime x) => x.toIso8601String().substring(0, 10);
String br(String s) => s.split('-').reversed.join('/');

bool temCpf(String s) {
  for (final m in RegExp(r'(?<!\d)\d{3}[. ]?\d{3}[. ]?\d{3}[- ]?\d{2}(?!\d)').allMatches(s)) {
    final n = m[0]!.replaceAll(RegExp(r'\D'), '').split('').map(int.parse).toList();
    if (n.toSet().length == 1) continue;
    int dv(int q) {
      var t = 0;
      for (var i = 0; i < q; i++) {
        t += n[i] * (q + 1 - i);
      }
      return (t * 10 % 11) % 10;
    }
    if (dv(9) == n[9] && dv(10) == n[10]) return true;
  }
  return false;
}

class App extends StatefulWidget {
  const App({super.key});
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  SharedPreferences? p;
  Map<String, dynamic> d = {'c': []};
  String busca = '';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((x) => setState(() {
          p = x;
          final s = x.getString('dados');
          if (s != null) d = jsonDecode(s);
        }));
  }

  void salvar() {
    p!.setString('dados', jsonEncode(d));
    setState(() {});
  }

  Future<void> abrir(String url) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) alerta('Não foi possível abrir', 'Confira se o WhatsApp ou o navegador está instalado.');
  }

  void zap(Map c, String texto) => abrir('https://wa.me/${c['fone']}?text=${Uri.encodeComponent(texto)}');
  String get eu => 'Aqui é ${d['v']['nome']}, da ${d['v']['loja']} ${d['v']['local']}';

  Future<void> alerta(String t, String m) => showDialog(
      context: context,
      builder: (x) => AlertDialog(title: Text(t), content: Text(m), actions: [TextButton(onPressed: () => Navigator.pop(x), child: const Text('Corrigir'))]));

  Widget campo(TextEditingController c, String r, [TextInputType? k]) =>
      TextField(controller: c, keyboardType: k, decoration: InputDecoration(labelText: r));

  Future<void> vendedor() async {
    final v = d['v'] ?? {};
    final n = TextEditingController(text: v['nome']), l = TextEditingController(text: v['loja']), o = TextEditingController(text: v['local']);
    await showDialog(
        context: context,
        builder: (x) => AlertDialog(
              title: const Text('Cadastro do vendedor'),
              content: SingleChildScrollView(child: Column(children: [campo(n, 'Seu nome'), campo(l, 'Loja'), campo(o, 'Localização')])),
              actions: [
                FilledButton(
                    onPressed: () {
                      if ([n, l, o].any((c) => c.text.trim().isEmpty)) return;
                      d['v'] = {'nome': n.text.trim(), 'loja': l.text.trim(), 'local': o.text.trim()};
                      salvar();
                      Navigator.pop(x);
                    },
                    child: const Text('Salvar'))
              ],
            ));
  }

  Future<void> novo() async {
    final n = TextEditingController(), f = TextEditingController(), o = TextEditingController();
    var data = DateTime.now().add(const Duration(days: 3));
    var ok = false;
    final c = await showDialog<Map>(
        context: context,
        builder: (x) => StatefulBuilder(
            builder: (x, set) => AlertDialog(
                  title: const Text('Novo cliente'),
                  content: SingleChildScrollView(
                      child: Column(children: [
                    const Text('⚠️ Não peça nem anote CPF ou dados sensíveis.'),
                    campo(n, 'Nome'),
                    campo(f, 'WhatsApp com DDD', TextInputType.phone),
                    campo(o, 'Observação (opcional)'),
                    TextButton(
                        onPressed: () async {
                          final e = await showDatePicker(context: x, initialDate: data, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 730)));
                          if (e != null) set(() => data = e);
                        },
                        child: Text('Retorno: ${br(iso(data))}')),
                    CheckboxListTile(value: ok, onChanged: (v) => set(() => ok = v!), title: const Text('Cliente autorizou o contato')),
                  ])),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(x), child: const Text('Cancelar')),
                    FilledButton(
                        onPressed: () {
                          if (temCpf('${n.text} ${o.text}')) {
                            alerta('⚠️ Parece que há um CPF aqui', 'Para proteger o cliente, este app não guarda CPF. Apague o número para salvar.');
                            return;
                          }
                          var t = f.text.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0+'), '');
                          if (t.length == 10 || t.length == 11) t = '55$t';
                          if (n.text.trim().isEmpty || !RegExp(r'^55\d{10,11}$').hasMatch(t) || !ok) {
                            alerta('Confira o cadastro', 'Preencha o nome, o WhatsApp com DDD e marque a autorização.');
                            return;
                          }
                          if ((d['c'] as List).any((k) => k['fone'] == t)) {
                            alerta('Número repetido', 'Este cliente já está na lista.');
                            return;
                          }
                          Navigator.pop(x, {'nome': n.text.trim(), 'fone': t, 'obs': o.text.trim(), 'data': iso(data)});
                        },
                        child: const Text('Salvar e saudar')),
                  ],
                )));
    if (c == null) return;
    (d['c'] as List).add(c);
    salvar();
    zap(c, 'Olá, ${c['nome']}! $eu. Foi um prazer atender você. Salve meu número e me responda com um "ok".');
  }

  Future<void> apagar(Map c) async {
    final sim = await showDialog<bool>(
        context: context,
        builder: (x) => AlertDialog(
              title: Text('⚠️ Apagar ${c['nome']}?'),
              content: const Text('Todos os dados serão apagados deste aparelho. Essa ação não pode ser desfeita.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Cancelar')),
                FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Apagar')),
              ],
            ));
    if (sim == true) {
      (d['c'] as List).remove(c);
      salvar();
    }
  }

  Widget cartao(Map c) {
    final hoje = iso(DateTime.now());
    final dia = c['data'] as String;
    final quando = dia.compareTo(hoje) < 0 ? 'Atrasado' : dia == hoje ? 'Hoje' : 'Retorno';
    final fim = iso(DateTime.parse(dia).add(const Duration(hours: 36)));
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(c['nome'], style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                IconButton(onPressed: () => apagar(c), icon: const Icon(Icons.close), tooltip: 'Apagar'),
              ]),
              Text('$quando: ${br(dia)}'),
              if (c['obs'] != '') Text(c['obs']),
              Wrap(spacing: 8, children: [
                FilledButton(onPressed: () => zap(c, 'Olá, ${c['nome']}! $eu. Posso te ajudar com o que conversamos?'), child: const Text('WhatsApp')),
                TextButton(
                    onPressed: () => abrir('https://calendar.google.com/calendar/render?action=TEMPLATE&text=${Uri.encodeComponent('Retornar: ${c['nome']}')}&dates=${dia.replaceAll('-', '')}/${fim.replaceAll('-', '')}'),
                    child: const Text('Pôr na agenda')),
                TextButton(
                    onPressed: () {
                      c['data'] = iso(DateTime.now().add(const Duration(days: 3)));
                      salvar();
                    },
                    child: const Text('Adiar 3 dias')),
              ]),
            ])));
  }

  Widget rodape() => TextButton(onPressed: () => abrir('https://planalto.gov.br/ccivil_03/_ato2015-2018/2018/lei/l13709.htm'), child: const Text('Conheça a LGPD (gov.br)'));

  @override
  Widget build(BuildContext context) {
    if (p == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (d['aceite']?['versao'] != versao || d['v'] == null) {
      return Scaffold(
          body: SafeArea(
              child: ListView(padding: const EdgeInsets.all(20), children: [
        const Text(politica),
        const SizedBox(height: 16),
        FilledButton(
            onPressed: () async {
              d['aceite'] = {'versao': versao, 'data': DateTime.now().toIso8601String()};
              p!.setString('dados', jsonEncode(d));
              if (d['v'] == null) await vendedor();
              setState(() {});
            },
            child: const Text('Li e aceito')),
        rodape(),
      ])));
    }
    final q = busca.toLowerCase();
    final lista = (d['c'] as List).cast<Map>().where((c) => c['nome'].toLowerCase().contains(q) || c['fone'].contains(q)).toList()
      ..sort((a, b) => (a['data'] as String).compareTo(b['data']));
    final hoje = iso(DateTime.now());
    final agora = lista.where((c) => (c['data'] as String).compareTo(hoje) <= 0);
    final depois = lista.where((c) => (c['data'] as String).compareTo(hoje) > 0);
    return Scaffold(
      appBar: AppBar(title: const Text('Retornos de hoje'), actions: [IconButton(onPressed: vendedor, icon: const Icon(Icons.person), tooltip: 'Meu cadastro')]),
      floatingActionButton: FloatingActionButton.extended(onPressed: novo, icon: const Icon(Icons.add), label: const Text('Cliente')),
      bottomNavigationBar: SafeArea(child: rodape()),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 90), children: [
        TextField(onChanged: (v) => setState(() => busca = v), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Buscar nome ou telefone')),
        if (agora.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Nenhum retorno para hoje.')),
        ...agora.map(cartao),
        if (depois.isNotEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Próximos')),
        ...depois.map(cartao),
      ]),
    );
  }
}
