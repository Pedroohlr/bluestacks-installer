# bluestacks-wipe

Script PowerShell standalone pra resetar (wipe) uma instância do BlueStacks pro
estado de fábrica — útil quando a identidade do dispositivo virtual (Android ID /
Google Ad ID) precisa ser regenerada.

## Como o BlueStacks guarda o estado

```
C:\ProgramData\BlueStacks_nxt\Engine\Pie64\
  Data.vhdx        (~6 GB)  <- estado ATUAL (apps, contas, Android ID / Ad ID)
  Data_orig.vhdx   (80 MB)  <- estado de FÁBRICA (snapshot pristine)
  Root.vhd         (~2 GB)  <- sistema (ROM), nunca tocado
```

**Wipe** = fechar o BlueStacks → (opcional) backup do `Data.vhdx` → copiar
`Data_orig.vhdx` por cima → religar. No boot seguinte, o Android regenera a
identidade do dispositivo.

## Uso

```powershell
.\wipe.ps1              # com backup (padrão)
.\wipe.ps1 -NoBackup    # pula o backup (mais rápido, sem como desfazer)
.\wipe.ps1 -BackupDir "E:\backups"   # força onde salvar o backup
```

Clique com o botão direito no arquivo → **Executar com PowerShell**, ou rode
pelo terminal.

O script escolhe automaticamente a melhor unidade pra guardar o backup
(prefere qualquer disco que não seja o `C:`, e só usa o `C:` se tiver margem
segura). Isso evita encher o disco e travar o boot do BlueStacks com
`Host disk full` — já aconteceu na prática com o backup (~6 GB) disputando
espaço num `C:` quase cheio.

## Depois do wipe

1. Dispensar o onboarding do Android (primeira vez após o reset).
2. Dispensar o onboarding da Play Store.
3. Reinstalar apps que não faziam parte do snapshot de fábrica, se precisar.

## Requisitos

- Windows com BlueStacks instalado (testado no BlueStacks 5, engine `Pie64`).
- PowerShell (nativo do Windows, nenhuma dependência extra).

## Aviso

Resetar a identidade de um dispositivo virtual pode violar os Termos de
Serviço de alguns serviços/apps. Use com responsabilidade.
