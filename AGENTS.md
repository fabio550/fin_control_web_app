# Orientações do projeto

## Execução após alterações

- No início de cada conversa de trabalho neste repositório, confirmar que o backend e o banco local respondem em `http://127.0.0.1:8000/health` e `http://127.0.0.1:8000/finance/state`.
- Se estiverem parados, iniciar primeiro o backend em uma sessão persistente. Depois iniciar ou reconectar o Flutter Chromium com `./flutter run -d chrome`.
- Após cada mudança no código, recarregar o app em execução (hot reload ou hot restart). Se o Flutter tiver encerrado, iniciar novamente com `./flutter run -d chrome`. Confirmar que o reload terminou antes de concluir.
- Aplicar recarga também para mudanças em assets e arquivos web; se o hot reload não os atualizar, fazer hot restart ou reiniciar o Flutter.
- Mudanças pequenas e visuais não exigem testes, conforme preferência do usuário. Para alterações maiores, escolher verificações proporcionais ao risco.
- Manter estas preferências ao retomar tarefas em novas conversas deste projeto.
- Em mudanças pontuais, leia apenas os trechos relevantes. Aguarde a conclusão dos comandos e consulte os logs em caso de falha. Amplie a investigação ou os testes quando houver uma dependência concreta.
