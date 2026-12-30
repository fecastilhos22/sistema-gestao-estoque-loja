import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:loja_estoque_api/conexao_banco.dart';
import 'package:postgres/postgres.dart';

Response _erro(int status, String mensagem) {
  return Response.json(statusCode: status, body: {'erro': mensagem});
}

Future<Response> onRequest(RequestContext context, String codigo) async {
  if (context.request.method != HttpMethod.post) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final corpo = await context.request.json() as Map<String, dynamic>;
  final quantidade = corpo['quantidade'];
  if (quantidade is! int || quantidade <= 0) {
    return _erro(
      HttpStatus.badRequest,
      'quantidade deve ser um inteiro maior que zero',
    );
  }

  final conexao = await abrirConexao();
  try {
    return await conexao.runTx<Response>((tx) async {
      final produto = await tx.execute(
        Sql.named(
          'SELECT id FROM produtos WHERE codigo = @codigo FOR UPDATE',
        ),
        parameters: {'codigo': codigo},
      );
      if (produto.isEmpty) {
        return _erro(HttpStatus.notFound, 'Produto $codigo não encontrado');
      }
      final produtoId = produto.first.first! as int;

      await tx.execute(
        Sql.named(
          'INSERT INTO entradas_estoque (produto_id, quantidade) '
          'VALUES (@id, @qtd)',
        ),
        parameters: {'id': produtoId, 'qtd': quantidade},
      );
      final atualizado = await tx.execute(
        Sql.named(
          'UPDATE produtos SET quantidade_atual = quantidade_atual + @qtd '
          'WHERE id = @id RETURNING quantidade_atual',
        ),
        parameters: {'id': produtoId, 'qtd': quantidade},
      );

      return Response.json(
        statusCode: HttpStatus.created,
        body: {
          'codigo': codigo,
          'quantidade_adicionada': quantidade,
          'quantidade_atual': atualizado.first.first,
        },
      );
    });
  } finally {
    await conexao.close();
  }
}
