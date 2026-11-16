# MonoPod Rules & Engineering Guidelines

Regras e diretrizes mandatórias para desenvolvimento, arquitetura, design, performance e testes do **MonoPod**.

---

## 1. Padrão Visual Apple & Human Interface Guidelines (HIG)

O design do MonoPod deve sempre parecer uma **aplicação nativa oficial da Apple**, seguindo rigorosamente as diretrizes do macOS:
- **Estética & Materiais do Sistema**:
  - Utilizar materiais de translucidez nativos (`.background(.ultraThinMaterial)`, `.regularMaterial`), visual effects e Liquid Glass quando apropriado.
  - Tipografia estritamente do sistema: **San Francisco Pro** (`.system(size:design:)`), **SF Pro Rounded** para ênfases e números, e **SF Mono** para dados técnicos, formatos e tamanhos.
  - Ícones padronizados via **SF Symbols** consistentes com a versão mais recente do macOS (ex: Sonoma/Sequoia).
  - Cores semânticas dinâmicas (`Color.accentColor`, `Color.primary`, `Color.secondary`, `Color(nsColor: .windowBackgroundColor)`), garantindo contraste WCAG AA perfeito em **Light Mode** e **Dark Mode**.
- **Layout & Navegação macOS**:
  - `NavigationSplitView` com barra lateral (Sidebar) organizada hierarquicamente em seções claras (Biblioteca, Playlists, Podcasts, Vídeos, Dispositivo).
  - Toolbar nativa macOS com ícones padronizados, estados ativos/inativos e tooltips explicativos (`.help(...)`).
  - Empty states amigáveis, elegantes e informativos com ilustrações ou ícones SF Symbols de tamanho adequado e chamadas claras para ação (ex: botões proeminentes).
  - Modais apresentados nativamente via `.sheet` com barras de título, botões de ação e cancelamento no rodapé (`LiquidGlassButton`), e suporte à tecla `Esc`.
  - Menus de contexto nativos (`.contextMenu`) para todas as entidades principais (músicas, playlists, shows, episódios).
  - Atalhos de teclado padrão (`⌘N` para nova playlist, `⌘R` para atualizar, `⌘E` para ejetar, `⌘,` para configurações).

---

## 2. Padrões Modernos de Swift (Swift 6+ / Concorrência Concorrente)

- **Concorrência Segura & Estruturada**:
  - Código estritamente em conformidade com **Swift 6** (Strict Concurrency Checking).
  - Uso mandatório de `async/await`, `TaskGroup`, `actor` e `@MainActor`.
  - Todas as estruturas de dados compartilhadas entre threads devem ser marcadas como `Sendable`.
- **UI Responsiva & Zero Bloqueio de Thread**:
  - **Invariante Crítica**: Proibido realizar I/O síncrono de disco, decodificação de áudio/vídeo, parsing de XML/RSS ou cálculos de hashing (Hash58/SHA-1) dentro do `@MainActor` ou da thread principal.
  - Operações pesadas devem rodar em background via `Task.detached(priority: .userInitiated)` ou serviços estruturados assíncronos, reportando progresso de volta ao `@MainActor`.
- **Gerenciamento de Memória & Ciclo de Vida**:
  - Evitar retain cycles (`[weak self]`) em closures e observers assíncronos.
  - Preferir tipos por valor (`struct`, `enum`, `let`) para imutabilidade e thread-safety.
  - Estado reativo modelado via `@Published` e `@ObservableObject` ou o macro `@Observable`.

---

## 3. Otimizações para Apple Silicon (ARM64)

- **Aceleração por Hardware**:
  - Transcodificação de vídeo com **VideoToolbox** (`VTCompressionSession`) forçando aceleração por hardware ARM (`kVTVideoEncoderSpecification_EnableHardwareAcceleratedVideoEncoder = kCFBooleanTrue`).
  - Pipeline de mídia com **AVFoundation** nativo, aproveitando o decodificador de hardware e Neural Engine/GPU quando aplicável.
  - Processamento de sinal de áudio e reamostragem utilizando **Accelerate / vDSP** para execução vetorial nativa em instruções NEON.
- **Eficiência de CPU & I/O**:
  - Criptografia e hashes (SHA-1, MD5, Hash58) acelerados por instruções de hardware da CPU Apple Silicon.
  - Leitura de mídia via buffers de tamanho ideal (128 KB a 1 MB) para discos externos USB e memórias flash de iPods, minimizando interrupções de I/O.
  - Compilação direcionada nativamente para `arm64-apple-macos` com Link-Time Optimization (LTO).

---

## 4. Multi-idiomas & Internacionalização Rigorosa

- **Inglês como Idioma Primário & Padrão**:
  - O idioma primário de todo o aplicativo é **Inglês (English)**.
  - Todos os identificadores, nomes de arquivos, fallbacks padrão, textos de log e exceções internas devem ser escritos prioritariamente em inglês.
- **Português como Idioma Secundário Localizado**:
  - Todo elemento textual da interface deve possuir suporte completo para **Português**, selecionável nas Preferências do aplicativo (`LocalizationManager`).
- **Zero Strings Hardcoded**:
  - Nenhuma string visível ao usuário final deve ser inserida em texto fixo dentro de views ou serviços.
  - Utilizar o `LocalizationManager` (`L10nKey`) ou verificações dinâmicas de idioma (`appState.loc.language == .portuguese ? ... : ...`), cobrindo botões, títulos, placeholders, badges, alertas e mensagens de progresso.

---

## 5. Clean Code & Princípios SOLID

- **Single Responsibility Principle (SRP)**:
  - Cada serviço e view possui uma única responsabilidade bem delineada.
  - Exemplo: `iTunesDBParser` apenas analisa binários; `iTunesDBWriter` apenas gera e serializa blocos binários; `ArtworkWriter` manipula tags de mídia; `PodcastDownloadService` orquestra downloads de episódios; `AppState` gerencia estado global da aplicação.
- **Open/Closed Principle (OCP)**:
  - Módulos abertos para extensão (ex: novos formatos de iPod, novos perfis de vídeo) e fechados para modificações desestabilizadoras.
- **Liskov Substitution & Interface Segregation**:
  - Protocolos pequenos e coesos para serviços (ex: detectores de dispositivo, encoders de vídeo, provedores de metadados).
- **Dependency Inversion (DIP)**:
  - Views não realizam chamadas diretas de I/O de baixo nível; comunicam-se via `AppState` ou serviços injetados.
- **Arquitetura em Camadas**:
  - `Domain/`: Entidades de negócio puras (`iPodTrack`, `iPodPlaylist`, `PodcastEpisode`, etc.), sem dependências de UI.
  - `Services/`: Serviços de lógica de negócio e hardware (`Audio/`, `Video/`, `Device/`, `Database/`).
  - `Infrastructure/`: Utilitários de baixo nível (`Localization/`, `Logging/`, `Security/`).
  - `Presentation/`: Views SwiftUI organizadas por feature (`Views/`, `Components/`, `Theme/`).

---

## 6. Integridade de Testes & Verificação Contínua

- **Suíte de Testes Automatizada**:
  - Todo algoritmo crítico (parsing do iTunesDB, escrita do banco de dados, cálculo de Hash58, parser de RSS de Podcasts, detecção de hardware) deve possuir testes unitários em `Tests/MonoPodTests`.
  - Executar `make test` antes de qualquer entrega ou release; a suíte deve passar com **100% de sucesso (zero falhas)**.
- **Ações Destrutivas Protegidas**:
  - Exclusões de faixas, substituições de playlists, operações de restauração de backup e sincronização em lote devem sempre exigir confirmação modal do usuário.

---

## 7. Instalação Limpa & Higiene de Cache (Clean Install Invariant)

- **Destino Único Obrigatório**:
  - O aplicativo deve ser instalado exclusivamente em `/Applications/MonoPod.app`.
  - Nunca permitir bundles compilados duplicados em `~/Applications/` ou soltos na raiz do repositório, evitando conflitos no LaunchServices e no Spotlight.
- **Procedimento Obrigatório (`make install`)**:
  1. Encerrar instâncias anteriores em execução (`killall MonoPod`).
  2. Remover versões anteriores ou duplicatas em `/Applications/` e `~/Applications/`.
  3. Limpar caches da aplicação (`~/Library/Caches/com.antigravity.monopod`).
  4. Remover o bundle local construído na raiz após a cópia para `/Applications/`.
  5. Recadastrar o aplicativo no LaunchServices (`lsregister -f /Applications/MonoPod.app`).
  6. Atualizar os caches do sistema (`qlmanage -r`, `killall Finder`).

---

## 8. Privacidade, Segurança & Telemetria Zero

- **Zero Telemetria**:
  - O MonoPod opera de forma 100% offline e local em relação aos dados do usuário.
  - Proibida a coleta de métricas, telemetria de uso, identificadores analíticos ou envio de relatórios de crash não solicitados.
- **Comunicações de Rede Estritamente Sob Demanda**:
  - Conexões de rede são permitidas exclusivamente para atender requisições diretas e intencionais do usuário:
    - Busca de capas HD online (Apple Music / MusicBrainz / CoverArtArchive).
    - Busca de metadados e pôsteres de TV (TVMaze).
    - Download de feeds RSS de Podcasts explicitamente configurados pelo usuário.
- **Segurança de Credenciais**:
  - Zero armazenamento de dados sensíveis ou senhas em texto puro.

---

## 9. Procedimento Obrigatório de Lançamento & Publicação (Source-Only Releases)

Ao lançar uma nova versão (`vX.Y.Z`) do **MonoPod**:
1. **Versionamento Semântico Rigoroso**:
   - Atualizar a versão em `Sources/MonoPod/Domain/Version/MonoPodVersion.swift` (`current`, `appVersion`).
   - Atualizar `Resources/Info.plist` (`CFBundleShortVersionString`).
   - Atualizar referências de versão e badges na documentação (`README.md`, `docs/`).
2. **Validação da Suíte de Testes**:
   - Rodar `make test` e garantir 100% de sucesso (zero falhas).
3. **Commit e Tag Git**:
   - Criar commit estruturado (`feat: release vX.Y.Z - ...`).
   - Criar tag Git anotada (`git tag -a vX.Y.Z -m "MonoPod vX.Y.Z"`).
   - Enviar commits e tags para o repositório remoto (`git push origin main --tags`).
4. **Publicação no GitHub Release (PROIBIDO anexar binários/zips)**:
   - Releases no GitHub devem conter **apenas** tags Git, commits e release notes em Markdown.
   - **NUNCA** anexar binários compilados, `.app` bundles ou arquivos `.zip` em Releases do GitHub (`gh release create vX.Y.Z --notes "..."` sem assets).
5. **Publicação da Formula Homebrew (Build from Source)**:
   - Caso utilize `joaooliveiratech/homebrew-tap`, executar `make release-cask` (ou `scripts/publish_homebrew.sh`), que calcula o SHA-256 do tarball de código-fonte da tag no GitHub (`refs/tags/vX.Y.Z.tar.gz`) e atualiza `Formula/monopod.rb` no `joaooliveiratech/homebrew-tap` — sem gerar ou subir `.zip` ou binários pré-compilados.
