# Apple Notes no Hermes Agent

Peça ao Hermes para criar uma nota formatada, encontrar uma anotação ou movê-la para outra pasta. A skill usa o `notes`, uma ferramenta em Swift que vem no pacote e conversa diretamente com o app Notas, sem controlar a tela.

O `notes` mostra contas e pastas, lista os títulos de uma pasta e permite criar, ler, editar, mover e apagar notas, uma por vez. Depois de uma alteração, confere o resultado no Mac. A sincronização com outros aparelhos depende do iCloud.

## Antes de começar

Você precisa de um Mac com o Hermes Agent e as Command Line Tools da Apple. Se ainda não tiver essas ferramentas, execute `xcode-select --install` no Terminal. Elas incluem o compilador Swift (`swiftc`). Na primeira vez que você usar o `notes`, a skill compila o programa automaticamente.

Para listar ou pesquisar títulos em várias pastas de uma só vez, a skill usa também o `memo`. É para instalar esse utilitário que você precisa do Homebrew.

## 1. Instale a skill

1. Nesta página, clique em **Code → Download ZIP** e descompacte o arquivo. Dentro da pasta `apple-notes-main` há outra pasta chamada `apple-notes`, contendo `SKILL.md` e `scripts/`. É essa pasta interna que você vai instalar.
2. No Finder, escolha **Ir → Ir para a Pasta** e abra `~/.hermes/skills/`. Se não houver uma pasta chamada `apple`, crie-a e abra-a.
3. Antes de copiar, confira se existe outra skill local chamada `apple-notes` em `skills/` ou em suas categorias. Se houver, mova sua pasta para um backup fora de `skills`, como `~/.hermes/skills-backup/` (crie a pasta de backup se necessário). Se já houver um backup com esse nome, escolha outro para não sobrescrevê-lo.
4. Copie para `~/.hermes/skills/apple/` a pasta `apple-notes` que veio no ZIP.
5. Abra uma nova conversa no Hermes.

Essa instalação é para o perfil padrão. Para um perfil com nome, substitua `~/.hermes/skills/` por `~/.hermes/profiles/NOME-DO-PERFIL/skills/` nos passos 2 e 4; crie e use a subpasta `apple` dentro desse diretório.

**Sobre a versão original:** o Hermes inclui uma skill `apple-notes`. A instalação acima substitui a cópia que estava nesse destino, sem alterar a cópia distribuída no código do Hermes. Na sincronização de skills do `hermes update`, versões locais modificadas são preservadas. Skills locais de mesmo nome em pastas diferentes podem gerar conflito; mantenha apenas uma ativa por perfil. Para restaurar a versão anterior, siga a orientação no final deste guia.

## 2. Instale o complemento para consultas em várias pastas

Com o Homebrew instalado, execute no Terminal:

```bash
brew tap antoniorodr/memo
brew install antoniorodr/memo/memo
```

O `notes` não depende do `memo` para criar, ler, editar, mover ou apagar notas. A pesquisa da skill procura palavras nos títulos. Para conferir o conteúdo, o Hermes abre cada nota selecionada com o `notes`.

## 3. Autorize o acesso

Ao usar o Apple Notes pela primeira vez, o macOS pode pedir permissão de **Automação**. Autorize o aplicativo que executa o Hermes. Para consultar ou alterar a permissão, abra **Ajustes do Sistema → Privacidade e Segurança → Automação**.

Para testar o acesso sem criar nem alterar notas, peça ao Hermes:

> Mostre as contas e pastas do Apple Notes com a quantidade de notas em cada uma, sem mostrar títulos nem conteúdo.

## 4. Teste a criação de uma nota

Em uma nova conversa, peça ao Hermes:

> Crie uma nota de teste no Apple Notes com o título “Teste apple-notes” e um parágrafo de conteúdo.

Informe uma pasta se quiser; sem pasta indicada, uma nota de teste vai para a pasta padrão `Notes` da conta principal, para não se misturar com a sua organização (as outras notas vão para a pasta existente que melhor combina com o assunto). Confira a nota no Mac: o título deve começar com `# `, marca de que ela ainda não foi revisada. Depois do teste, você pode apagá-la.

## O que acontece com as notas existentes

- **Edição:** o `notes` confere o título e substitui o corpo inteiro. Recusa a edição se houver anexos ou se detectar que a nota mudou durante a operação. Alguns formatos do app, como o estado das caixas de seleção, podem se perder na edição.
- **Exclusão:** o `notes` envia a nota para `Recently Deleted` e mostra o comando para recuperá-la enquanto ela estiver lá. Se não identificar essa pasta pelo nome, não apaga a nota.
- **Notas protegidas por senha:** o `notes` não as edita, move nem apaga.
- **Pastas:** o `notes` usa as pastas existentes. Não cria, renomeia nem apaga pastas.

## Se precisar de ajuda

- **Permissão negada:** confira Automação e o aplicativo que está executando o Hermes.
- **`swiftc` não encontrado:** instale as Command Line Tools da Apple com `xcode-select --install`.
- **`memo: command not found`:** confira a instalação e se o Homebrew está no PATH.
- **Skill não aparece:** confira o caminho do perfil e abra uma nova conversa.
- **Nota não aparece no iPhone:** verifique a sincronização de Notas no iCloud.

Para voltar à versão local anterior, retire a pasta instalada `apple-notes` de `skills` e devolva ao mesmo local o backup que você fez. Se não havia versão local anterior, retire a pasta instalada e verifique qual skill o Hermes carrega em uma nova conversa.

## Sobre os arquivos

`SKILL.md` contém as instruções para o Hermes. O script `scripts/notes` compila `scripts/notes.swift` no primeiro uso e quando o código-fonte é mais recente que o programa compilado. O executável fica em `bin/notes`, dentro da skill, e não entra no Git. Para ver os comandos disponíveis, execute `scripts/notes --help` na pasta que contém `SKILL.md`.

O autor usa uma organização inspirada no PARA, com pastas como `___ARQUIVO`, `___ÁREAS`, `___PROJETOS`, `___RECURSOS` e `___REVISAO`. São apenas exemplos; a skill não exige essa estrutura.
