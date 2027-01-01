import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:loja_estoque_api/conexao_banco.dart';
import 'package:loja_estoque_api/models/produto.dart';
import 'package:postgres/postgres.dart';

Response _erro(int status, String mensagem) {
  return Response.json(statusCode: status, body: {'erro': mensagem});
}

double? _numero(Object? bruto) {
  if (bruto == null) return null;
  return double.tryParse('$bruto');
}

Future<Response> onRequest(RequestContext context, String codigo) async {
  switch (context.request.method) {
    case HttpMethod.get:
      return _consultar(codigo);
    case HttpMethod.patch:
      return _editar(context, codigo);
    case HttpMethod.delete:
    case HttpMethod.head:
    case HttpMethod.options:
    case HttpMethod.post:
    case HttpMethod.put:
      return Response(statusCode: HttpStatus.methodNotAllowed);
  }
}

Future<Response> _consultar(String codigo) async {
  final conexao = await abrirConexao();
  try {
    final resultado = await conexao.execute(
      Sql.named('SELECT * FROM produtos WHERE codigo = @codigo'),
      parameters: {'codigo': codigo},
    );
    if (resultado.isEmpty) {
      return _erro(HttpStatus.notFound, 'Produto $codigo não encontrado');
    }
    final produto = Produto.fromRow(resultado.first.toColumnMap());
    return Response.json(body: produto.toJson());
  } finally {
    await conexao.close();
  }
}

Future<Response> _editar(RequestContext context, String codigo) async {
  final corpo = await context.request.json() as Map<String, dynamic>;

  if (corpo.containsKey('quantidade_atual')) {
    return _erro(
      HttpStatus.badRequest,
      'O estoque muda por venda ou por entrada, não por edição',
    );
  }

  const textos = ['nome', 'categoria', 'marca', 'fornecedor', 'tamanho', 'cor'];
  for (final campo in textos) {
    final valor = corpo[campo];
    if (valor != null && (valor is! String || valor.trim().isEmpty)) {
      return _erro(HttpStatus.badRequest, '$campo deve ser um texto');
    }
  }

  final custo = _numero(corpo['custo']);
  if (corpo['custo'] != null && (custo == null || custo < 0)) {
    return _erro(HttpStatus.badRequest, 'custo deve ser um número válido');
  }
  final venda = _numero(corpo['valor_venda']);
  if (corpo['valor_venda'] != null && (venda == null || venda <= 0)) {
    return _erro(HttpStatus.badRequest, 'valor_venda deve ser maior que zero');
  }
  final minimo = corpo['estoque_minimo'];
  if (minimo != null && (minimo is! int || minimo < 0)) {
    return _erro(HttpStatus.badRequest, 'estoque_minimo deve ser 0 ou mais');
  }

  const campos = [...textos, 'custo', 'valor_venda', 'estoque_minimo'];
  if (!campos.any((c) => corpo[c] != null)) {
    return _erro(HttpStatus.badRequest, 'Informe ao menos um campo');
  }

  final conexao = await abrirConexao();
  try {
    final resultado = await conexao.execute(
      Sql.named('''
        UPDATE produtos SET
          nome = COALESCE(CAST(@nome AS TEXT), nome),
          categoria = COALESCE(CAST(@categoria AS TEXT), categoria),
          marca = COALESCE(CAST(@marca AS TEXT), marca),
          fornecedor = COALESCE(CAST(@fornecedor AS TEXT), fornecedor),
          tamanho = COALESCE(CAST(@tamanho AS TEXT), tamanho),
          cor = COALESCE(CAST(@cor AS TEXT), cor),
          custo = COALESCE(CAST(CAST(@custo AS TEXT) AS NUMERIC), custo),
          valor_venda =
            COALESCE(CAST(CAST(@valor_venda AS TEXT) AS NUMERIC), valor_venda),
          estoque_minimo =
            COALESCE(CAST(@estoque_minimo AS INTEGER), estoque_minimo)
        WHERE codigo = @codigo
        RETURNING *
      '''),
      parameters: {
        'codigo': codigo,
        for (final campo in textos) campo: (corpo[campo] as String?)?.trim(),
        'custo': custo?.toStringAsFixed(2),
        'valor_venda': venda?.toStringAsFixed(2),
        'estoque_minimo': minimo,
      },
    );
    if (resultado.isEmpty) {
      return _erro(HttpStatus.notFound, 'Produto $codigo não encontrado');
    }
    final produto = Produto.fromRow(resultado.first.toColumnMap());
    return Response.json(body: produto.toJson());
  } finally {
    await conexao.close();
  }
}
