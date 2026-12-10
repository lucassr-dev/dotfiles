# Restaurar uma estação de trabalho

O instalador restaura os aplicativos disponíveis no catálogo e as configurações
versionadas. Dados pessoais de aplicativos, licenças, sessões e credenciais devem
vir do backup ou serviço de sincronização correspondente.

## Começar

| Sistema | Ponto de partida | Fontes de pacotes |
| --- | --- | --- |
| Linux e WSL | Bash 4.4+, Git e acesso ao gerenciador da distribuição | APT, DNF, Pacman ou Zypper. O catálogo de apps varia por distribuição. |
| macOS Apple Silicon e Intel | Git, Homebrew e `brew install bash` | Homebrew Formulae e Casks. |
| Windows | Git for Windows, Git Bash e WinGet disponível para a conta | WinGet e fallbacks específicos para Chocolatey ou Scoop. |

Em um computador usado, clone fora de `~/.config` quando esse diretório já tiver
arquivos. Use uma conta comum. As etapas de pacotes podem pedir elevação.

```bash
bash install.sh --list-stages
bash install.sh --list-profiles
bash install.sh doctor
bash install.sh diff
bash install.sh --profile=minimo --dry-run
bash install.sh --profile=minimo
```

O modo interativo mostra o plano antes da primeira etapa. Pressione **A** para
aplicar ou **S** para cancelar. Use **0–8** para ajustar as seleções.
O perfil aplica a seleção diretamente. Em máquinas usadas, a opção interativa
`--confirm-overwrite` permite aprovar cada substituição. A cópia de um arquivo
inalterado é pulada. Arquivos substituídos pelas rotinas de cópia recebem backup em
`~/.bkp-*`.

## Compor a restauração

Use um perfil por tipo de estação, com a mesma sintaxe dos arquivos em
[`profiles/`](../profiles/). As chaves ausentes usam os padrões do instalador.
Uma lista vazia seleciona zero itens. Use arquivos com permissão `600` ou `644`.

```bash
# Restaurar só as configurações escolhidas no perfil.
bash install.sh --profile=./estacao.conf --only=configs

# Preparar dependências, ferramentas e suas configurações.
bash install.sh --profile=./estacao.conf --only=base,cli,configs

# Restaurar chaves cifradas por senha em um terminal.
bash install.sh --only=ssh
```

`--only` delimita as etapas. Se o instalador detectar uma instalação pendente no
modo interativo, Enter retoma o plano salvo, N permite montar outro plano e S sai.
O novo checkpoint só é gravado ao aplicar o plano. A simulação preserva o
checkpoint e escreve a prévia no terminal. Em uma execução por perfil, o perfil e
as etapas passadas na linha de comando definem o plano daquela execução.

`export` captura as configurações atuais para revisão com `git status`.
`sync` exporta primeiro e instala em seguida. Em uma máquina usada, escolha
`install` quando a intenção for aplicar a versão do repositório ao sistema.
Para SSH em automação, habilite `copy_ssh = 1` e use uma identidade age que
corresponda ao destinatário usado na cifragem. Conflitos de chaves existentes são
preservados em execução por perfil.

## Validação

`bash scripts/verify_restore.sh` usa um home temporário com espaço e acentos no
caminho. Exercita as entradas públicas do instalador e compara o resultado byte
a byte em quatro cenários: simulação, restauração em home vazio, reexecução e
substituição em home usado com backup. O workflow
[Validate](../.github/workflows/validate.yml) roda esse teste e a simulação completa
em Ubuntu x64, macOS Apple Silicon, macOS Intel e Windows com Git Bash. A suíte Bats
valida também os argumentos enviados a gerenciadores simulados.

Para validar o catálogo em cada plataforma, rode uma instalação real em uma VM
descartável e use um perfil pequeno com pelo menos um pacote ainda ausente.
Verifique o binário e sua versão em um novo shell, rode o mesmo perfil uma segunda
vez, e compare as configurações restauradas. A matriz atual exercita o instalador
nativo em um home isolado. As instalações reais de pacotes, fontes e aplicativos
GUI precisam de validação adicional. Repita o teste em Fedora, Arch, openSUSE e
WSL se esses ambientes fizerem parte do suporte publicado.

### Consultar o GitHub Actions privado

A conta do GitHub CLI precisa ver o repositório e ter leitura de Actions.
`git ls-remote origin` por SSH valida o acesso Git. A API usa a conta autenticada
no `gh` e pode retornar 404 se ela não estiver autorizada para esse recurso.

```bash
gh auth status
gh run list --repo lucassr-dev/.config --workflow validate.yml --limit 5
gh run view ID_DA_EXECUCAO --repo lucassr-dev/.config --log-failed
```

Consulte [o diagnóstico oficial de 404](https://docs.github.com/en/rest/using-the-rest-api/troubleshooting-the-rest-api#404-not-found-for-an-existing-resource)
e a [referência de runners](https://docs.github.com/en/actions/reference/runners/github-hosted-runners).
Valide o SHA que contém as mudanças. Uma execução de outro SHA dá evidência
apenas sobre aquela revisão.

## Plano, inventário e relatório

```bash
bash install.sh plan --profile=terminal-unix --only=base,cli,runtimes,configs,fontes,temas
bash install.sh plan --profile=terminal-unix --json
bash install.sh inventory --profile=terminal-unix
bash install.sh --profile=terminal-unix --dry-run --report-json=./resultado.json
```

Em Windows, use `terminal-windows` para o perfil com Git Bash e WinGet. Em
Linux e macOS, `terminal-unix` inclui FZF, mise, Atuin, Difftastic e tmux.
O plano mostra a ordem das etapas. A saída JSON acrescenta plataforma,
arquitetura, ferramentas básicas encontradas, seleções do perfil e fontes de
pacotes. `candidate` representa uma fonte resolvida pelo instalador.
`unresolved` indica que a entrada pode precisar de um gerenciador adicional,
de um instalador próprio ou de revisão do catálogo.

O inventário JSON pode ser versionado após revisão. Ele registra a origem das
seleções e a versão quando a ferramenta expõe uma versão conhecida no PATH.
Para capturar também a lista que o gerenciador da máquina conhece, use
`--native-output=CAMINHO`. No macOS, o arquivo é um Brewfile. No Windows, é
o JSON do WinGet com versões quando disponíveis. Em Linux, é uma cópia do
inventário de perfil. O manifesto nativo da máquina pode incluir apps do usuário.
Revise o conteúdo antes de publicá-lo.

O relatório solicitado por `--report-json` contém `schema_version: 1`, código de
saída, contagem de falhas e estados por etapa. As etapas podem aparecer como
`pending`, `simulated`, `success`, `warning` ou `error`. Pedir um relatório em
`--dry-run` grava apenas o arquivo de relatório indicado.

## Reverter uma restauração

Backups novos guardam um manifesto de caminhos. A prévia lista os alvos e não
escreve. Aplicar substitui cada alvo pela versão do backup e guarda uma cópia
do estado atual em um novo diretório de backup.

```bash
bash install.sh rollback --from="$HOME/.bkp-AAAAMMDD-HHMMSS-AAAAAA"
bash install.sh rollback --from="$HOME/.bkp-AAAAMMDD-HHMMSS-AAAAAA" --apply
```

A reversão automatizada cobre caminhos dentro do home com diretórios-pai
existentes. Backups antigos sem manifesto e configurações fora do home exigem
restauração manual. O checkpoint novo também tem uma versão de formato e lê
seus campos como dados. Checkpoints locais anteriores ainda passam pela rotina
de compatibilidade, após validação de proprietário e permissões.

## Interface disponível

![Saída real do plano, renderizada em terminais de 84 e 38 colunas](terminal-preview.png)

O plano usa duas colunas quando há espaço e uma coluna no terminal estreito.
A revisão interativa mantém **A** para aplicar, **S** para sair e as teclas
numéricas para editar. O resultado de cada etapa tem rótulo textual.

```bash
bash install.sh plan --profile=terminal-unix --ui-theme=light
bash install.sh plan --profile=terminal-unix --plain
DOTFILES_REDUCED_MOTION=1 bash install.sh
```

A paleta escura é o padrão. `--ui-theme=light` usa texto escuro para fundos claros.
`--plain` usa os menus Bash e desativa cor, limpeza de tela, animação e molduras
do progresso. Com `NO_COLOR=1`, o FZF usa o esquema monocromático.
Em uma sessão interativa compatível, o download de scripts mostra a barra
do curl enquanto transfere dados. O log mantém o resultado de cada etapa.

## Ferramentas e validação em 2026

- **FZF** busca nas listas e **Gum** apresenta confirmações quando instalado. O modo Bash mantém a navegação por teclado sem depender dos dois.
- **mise** organiza runtimes. Fixe as versões no projeto quando precisar
  reproduzir o ambiente.
- **Atuin** ajuda a pesquisar o histórico do shell. A sincronização pode ser
  configurada nas máquinas que precisam compartilhar o histórico.
- **Difftastic** apoia a leitura estrutural de código; o Git continua responsável
  por gerar e aplicar patches. O perfil Windows inclui **Delta**.
- **tmux** divide sessões e painéis no perfil Unix. **Zellij** continua selecionável
  onde houver uma fonte compatível.
- **actionlint**, **ShellCheck** e **Bats** verificam o workflow, a sintaxe e o
  comportamento. A suite exercita erro de download, cancelamento em TTY,
  reexecução, recuperação e os IDs nativos de APT, DNF, Pacman e Zypper.

O catálogo ainda depende dos registries dos fornecedores para confirmar
disponibilidade de pacotes e artefatos por arquitetura. A matriz de CI cobre
o instalador nativo; instalações reais de todo o catálogo exigem ambientes
descartáveis e podem variar por versão da distribuição e da fonte.

Referências
[Command Line Interface Guidelines](https://clig.dev/) ·
[Homebrew Bundle](https://docs.brew.sh/Brew-Bundle-and-Brewfile) ·
[WinGet export](https://learn.microsoft.com/windows/package-manager/winget/export) ·
[actionlint](https://github.com/rhysd/actionlint).
