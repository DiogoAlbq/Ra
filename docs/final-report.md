# Ra — relatório de implementação

## Implementado

- `ra`: launcher Bash, perfis, álgebra, passthrough Steam, migração e opção Steam.
- `thoth`: diagnóstico, bundle local e cache com limpeza confirmada.
- `maat`: validação/diff e operações de configuração no caminho híbrido.
- `khepri`: telemetria somente leitura com estados `Unavailable`.
- `seshat`: eventos JSONL opt-in com ambiente allowlisted.
- `sopdu`: gravação, listagem e comparação de medições.
- `ptah`: inspeção somente leitura de prefixos Proton.
- `hathor`: listagem e validação de AppID/manifests.
- `wadjet`: verificações de executável, prefixo e biblioteca montada.
- `khnum`: DLL list/backup/swap/restore, PE check e hashes antes/depois.
- `shu`: diagnóstico de integrações sem escritas no sistema.
- Workspace Rust com crates compartilhados e binários das funções principais.
- Migração com backup timestamped e preservação de comentários/ordem.

## Builds e limites

O build híbrido mantém o lançamento em Bash e chama Rust apenas para funções
opcionais. O build Bash funciona sem código compilado. Nenhum build implementa
overclock, voltage control, power limit ou fan setter.

Horus é um protótipo Vulkan compilável, mas permanece desabilitado: a camada
ainda não possui encaminhamento completo e validado para o próximo layer/driver.
Não há fallback automático para MangoHud.

## Verificação

Executados no WSL:

```text
bash tests/test_helios.sh       51 passed, 0 failed
bash tests/test_ra.sh           passed
bash tests/test_safety.sh       passed
cargo fmt --all -- --check      passed
cargo test --workspace          passed
cargo clippy --workspace --all-targets -- -D warnings  passed
```

Também foram testados `nvidia-smi` real, telemetria, bundle, migração,
passthrough Steam, layout Steam simulado e prefixo Proton simulado.

## Medição

Os números e comandos estão em [measurement.md](measurement.md). Bash,
híbrido e Rust reportaram `0.00 s` em cinco execuções cada na resolução de
centésimos usada pelo medidor; isso não prova diferença de desempenho.

## Pendências

- completar e validar o encaminhamento Vulkan do Horus em NVIDIA Wayland/X11;
- validação em desktop Linux nativo com Steam, jogos e bibliotecas reais;
- adapters Heroic/Lutris/Bottles/umu;
- ampliar operações opt-in de Shu após snapshot/reversão robustos.
