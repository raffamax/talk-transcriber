# Talk Transcriber

O Talk Transcriber transforma o áudio recebido de uma track do REAPER em texto em português em tempo real.

O projeto é composto por três partes:

- Um plugin VST3 para capturar o áudio e identificar o operador.
- Um servidor local em C++ que recebe o áudio por UDP, detecta as falas e usa `whisper.cpp` para transcrever.
- Um dashboard web que recebe as transcrições por WebSocket.

O processamento é local. O áudio não precisa ser enviado para um serviço externo.

## Requisitos

- macOS Intel ou Apple Silicon
- Node.js 22
- CMake 3.22 ou superior
- Xcode Command Line Tools
- REAPER
- JUCE
- whisper.cpp
- IXWebSocket

As dependências externas podem ser baixadas assim:

```sh
git clone https://github.com/juce-framework/JUCE.git "$HOME/JUCE"
git clone https://github.com/ggerganov/whisper.cpp.git "$HOME/whisper.cpp"
git clone https://github.com/machinezone/IXWebSocket.git "$HOME/ixwebsocket"
```

## Instalação

No macOS, se você recebeu uma cópia completa deste projeto, pode dar duplo clique em **Talk Transcriber Installer.command**. Ele abre o Terminal e executa toda a instalação automaticamente.

Para executar toda a instalação automaticamente no macOS, a partir da raiz do projeto:

```sh
./install-macos.sh
```

O script verifica o Xcode Command Line Tools, instala o CMake via Homebrew se
necessário e instala globalmente o Node.js 22 pelo pacote oficial da Node.js.
Depois baixa as dependências externas e o modelo Whisper, compila o servidor,
compila o VST3 universal e instala as dependências do dashboard. O `postinstall`
do npm copia o plugin para a pasta de plugins do usuário.

O Homebrew, o Xcode Command Line Tools e o download do modelo podem solicitar autorização ou interação do macOS.

Para escolher outro diretório para as dependências externas:

```sh
TALK_TRANSCRIBER_DEPS_DIR="$HOME/Developer" ./install-macos.sh
```

O script pode ser executado novamente. Dependências e modelos que já existirem serão reutilizados.

O Node.js 22 e o npm ficam disponíveis em `/usr/local/bin`. A instalação global
pode pedir a senha de administrador. Se o macOS solicitar a instalação do Xcode
Command Line Tools, conclua essa etapa e abra o instalador novamente.

Para criar um instalador `.dmg` no macOS:

```sh
./build-dmg.sh
```

Abra `dist/Talk Transcriber Installer.dmg` e dê duplo clique em
`Talk Transcriber Installer.command` no volume montado. A instalação usa a
internet para baixar as dependências, o Node.js 22 (se necessário) e o modelo.
O Terminal mostra cada etapa e a saída dos dois builds do CMake.

Depois dos builds, o instalador coloca `Talk Transcriber.app` em
`/Applications`. O projeto e o modelo ficam em
`~/Library/Application Support/Talk Transcriber/projeto` para a conta que fez
a instalação. Você pode ejetar o DMG ao concluir.

Para maior precisão, prefira o modelo `medium` (mais lento e com maior consumo de memória):

```sh
cd /caminho/para/talk-transcriber
mkdir -p models
curl -L "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-medium.bin" \
  -o models/ggml-medium.bin

# O start-server.sh escolhe o medium automaticamente quando ele existir.
# O small continua sendo usado como fallback.
```

Compile o servidor:

```sh
cmake -S . -B build-runtime \
  -DCMAKE_BUILD_TYPE=Release \
  -DWHISPER_DIR="$HOME/whisper.cpp" \
  -DIXWEBSOCKET_DIR="$HOME/ixwebsocket" \
  -DTALK_TRANSCRIBER_BUILD_PLUGIN=OFF \
  -DTALK_TRANSCRIBER_BUILD_TESTS=OFF

cmake --build build-runtime --target talk-transcriber-server --parallel 2 --verbose
```

Compile o VST3 universal para Intel e Apple Silicon:

```sh
cmake -S . -B build-universal \
  -DCMAKE_BUILD_TYPE=Release \
  -DJUCE_DIR="$HOME/JUCE" \
  -DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
  -DTALK_TRANSCRIBER_BUILD_PLUGIN=ON \
  -DTALK_TRANSCRIBER_BUILD_SERVER=OFF \
  -DTALK_TRANSCRIBER_BUILD_TESTS=OFF

cmake --build build-universal --target TalkCapture_VST3 --parallel 2 --verbose
```

Instale as dependências do dashboard e copie o VST3 para a pasta de plugins do usuário:

```sh
npm install
```

Para reinstalar somente o VST3 depois de uma nova compilação:

```sh
npm run install-vst
```

## Execução local

Depois de instalar pelo DMG, abra **Talk Transcriber** na pasta Aplicativos.
Se instalou a partir do código-fonte, abra **Talk Transcriber.command** na raiz
do projeto. O Terminal mostra a saída do servidor e do dashboard, e o navegador
abre automaticamente quando o dashboard está pronto.

Para encerrar, volte à janela do Terminal e pressione `Ctrl+C`.

Também é possível iniciar os dois serviços pelo terminal:

```sh
./start all
# ou
npm run all
```

Abra um terminal e inicie o servidor:

```sh
npm run server
```

Abra outro terminal e inicie o dashboard:

```sh
npm run web
```

O navegador padrão será aberto automaticamente em [http://localhost:3000](http://localhost:3000).

O servidor usa as portas UDP `39741` e WebSocket `39742`.

## Configuração no REAPER

1. Crie uma track no REAPER.
2. Adicione o plugin `Talk Capture` como efeito VST3.
3. Digite o nome do operador, incluindo espaços se necessário, como `talk 01`.
4. Clique em **Salvar**.
5. Mantenha **Capture enabled** ativado.
6. Inicie o servidor e o dashboard.
7. Fale no canal da track e acompanhe o resultado no navegador.

O plugin mantém o áudio em pass-through. A captura é enviada ao servidor local em uma thread separada.

## Acesso pela rede local

O dashboard pode ser acessado por outro dispositivo conectado à mesma rede. Use o endereço IP do Mac:

```text
http://IP_DO_MAC:3000
```

O servidor WebSocket aceita conexões na rede local pela porta `39742`. O firewall do macOS precisa permitir as conexões quando solicitado.

## Estrutura principal

```text
plugin/     Plugin JUCE/VST3
server/     Servidor nativo e integração com whisper.cpp
protocol/   Protocolo dos pacotes de áudio UDP
web/        Dashboard Next.js
scripts/    Comandos de instalação e execução
models/     Modelos locais do Whisper, ignorados pelo Git
```
