# 🔐 Força bruta e password spraying com Kali Linux e Medusa

Projeto prático do **Bootcamp Santander Cibersegurança — DIO**.
Simulação controlada de ataques de força bruta contra FTP, formulário web (DVWA) e SMB, com validação dos acessos e recomendações de mitigação ligadas a frameworks de mercado.

> ⚠️ **Aviso legal.** Tudo aqui foi executado em um laboratório isolado, contra máquinas virtuais próprias e deliberadamente vulneráveis. Testar autenticação de sistemas de terceiros sem autorização por escrito é crime no Brasil (Lei 12.737/2012, art. 154-A do Código Penal). Os scripts deste repositório recusam IPs que não sejam de rede privada.

---

## 📑 Sumário

1. [Objetivo](#-objetivo)
2. [Ambiente](#-ambiente)
3. [Estrutura do repositório](#-estrutura-do-repositório)
4. [Reconhecimento](#1-reconhecimento)
5. [Cenário 1 — FTP](#2-cenário-1--força-bruta-em-ftp)
6. [Cenário 2 — Formulário web (DVWA)](#3-cenário-2--formulário-web-dvwa)
7. [Cenário 3 — SMB: enumeração + password spraying](#4-cenário-3--smb-enumeração--password-spraying)
8. [Resultados](#-resultados)
9. [Mitigação](#-mitigação)
10. [Aprendizados e armadilhas](#-aprendizados-e-armadilhas)
11. [Referências](#-referências)

---

## 🎯 Objetivo

- Entender como funciona um ataque de força bruta em três serviços diferentes (FTP, Web e SMB).
- Diferenciar **força bruta** (muitas senhas contra um usuário) de **password spraying** (poucas senhas contra muitos usuários).
- Usar o Medusa para auditoria em ambiente controlado e registrar evidências.
- Propor defesas concretas para cada falha encontrada.

| Técnica | O que é | MITRE ATT&CK |
|---|---|---|
| Password guessing | Testar várias senhas para uma conta | [T1110.001](https://attack.mitre.org/techniques/T1110/001/) |
| Password spraying | Testar uma senha comum em várias contas, abaixo do limite de bloqueio | [T1110.003](https://attack.mitre.org/techniques/T1110/003/) |
| Account discovery | Descobrir nomes de usuário válidos antes do ataque | [T1087](https://attack.mitre.org/techniques/T1087/) |

---

## 🧪 Ambiente

| Item | Detalhe |
|---|---|
| Virtualização | Microsoft Hyper-V (Windows) |
| Atacante | Kali Linux — `192.168.56.10` |
| Alvo | Metasploitable 2 — `192.168.56.101` (inclui o DVWA em `/dvwa`) |
| Rede | Switch virtual **interno** `LabMedusa` (`192.168.56.0/24`), sem acesso à internet |
| Ferramentas | Medusa, Nmap, enum4linux, smbclient, cliente ftp, navegador |

### Sobre a rede

O enunciado fala em VirtualBox com "rede interna (host-only)". No Hyper-V os equivalentes são os tipos de switch virtual:

| Switch do Hyper-V | Equivale no VirtualBox a | Quem se enxerga | Uso aqui |
|---|---|---|---|
| **Interno** | Host-only | As VMs entre si **e** o Windows hospedeiro | ✅ Escolhido: permite abrir o DVWA pelo navegador do host |
| **Privado** | Rede interna | Só as VMs entre si | Mais isolado, também serve |
| Externo / Default Switch | Bridge / NAT | Rede da casa / internet | ❌ Nunca para o Metasploitable: ele é vulnerável de propósito |

O switch interno **não tem DHCP**, por isso os IPs foram configurados à mão.

### Passo a passo

1. **Criar o switch** (PowerShell como administrador):

   ```powershell
   New-VMSwitch -Name "LabMedusa" -SwitchType Internal
   New-NetIPAddress -InterfaceAlias "vEthernet (LabMedusa)" -IPAddress 192.168.56.1 -PrefixLength 24
   ```

2. **Kali:** usar a imagem pronta para Hyper-V do site oficial do Kali (ou instalar pela ISO), conectar a placa de rede ao switch `LabMedusa` e definir o IP fixo `192.168.56.10/24` (ex.: `sudo nmcli con mod "Wired connection 1" ipv4.method manual ipv4.addresses 192.168.56.10/24` e reconectar).

3. **Metasploitable 2:** ele vem como `.vmdk` (formato VMware/VirtualBox), e o Hyper-V usa `.vhd`/`.vhdx`.
   - Converter o disco, por exemplo com `qemu-img convert -O vhdx Metasploitable.vmdk Metasploitable.vhdx` ou com o StarWind V2V Converter.
   - Criar a VM como **Geração 1** (o sistema é antigo e não dá boot em UEFI) apontando para o disco convertido.
   - **Remover o "Adaptador de rede" padrão e adicionar um "Adaptador de rede herdado" (Legacy Network Adapter)** ligado ao `LabMedusa`. O kernel do Metasploitable 2 (Ubuntu 8.04) não tem driver para a placa sintética do Hyper-V; sem a herdada, a VM liga sem rede.
   - Dentro da VM (login `msfadmin` / `msfadmin`), fixar o IP em `/etc/network/interfaces`:

     ```
     auto eth0
     iface eth0 inet static
         address 192.168.56.101
         netmask 255.255.255.0
     ```

     e aplicar com `sudo /etc/init.d/networking restart`.

4. **Teste:** no Kali, `ping 192.168.56.101`. No Windows, abrir `http://192.168.56.101/dvwa`.

📸 *Prints: `images/01-rede-hyperv.png`, `images/02-ips.png`*

---

## 📁 Estrutura do repositório

```
.
├── README.md
├── wordlists/
│   ├── usuarios.txt        # usuários para FTP e SMB
│   ├── senhas.txt          # senhas para força bruta
│   ├── spray.txt           # 3 senhas comuns para o spraying
│   ├── usuarios-dvwa.txt   # usuários do DVWA
│   └── senhas-dvwa.txt     # senhas do DVWA
├── scripts/
│   ├── _comum.sh           # trava de IP privado + gravação de evidências
│   ├── 01_recon.sh
│   ├── 02_ftp_bruteforce.sh
│   ├── 03_dvwa_bruteforce.sh
│   ├── 03b_dvwa_brute_page.sh
│   └── 04_smb_enum_spray.sh
├── evidencias/             # saídas reais dos comandos (geradas pelos scripts)
└── images/                 # capturas de tela
```

**Sobre as wordlists:** são pequenas de propósito, com credenciais padrão conhecidas do Metasploitable e do DVWA misturadas a senhas comuns. Isso deixa o laboratório rápido e didático. Numa auditoria real usam-se listas maiores (ex.: `/usr/share/wordlists/rockyou.txt`) e listas montadas a partir do contexto do alvo.

**Como rodar:**

```bash
chmod +x scripts/*.sh
./scripts/01_recon.sh 192.168.56.101
```

Cada script mostra a saída na tela e grava uma cópia com data e comando em `evidencias/`.

---

## 1. Reconhecimento

```bash
nmap -sV -p 21,22,80,139,445 192.168.56.101
```

**Saída obtida:**

```text
<cole aqui a saída real do nmap>
```

**Leitura:** _<descreva as portas abertas e versões, ex.: FTP (vsftpd), HTTP (Apache), SMB (Samba)>_

📸 *Print: `images/03-nmap.png`*

---

## 2. Cenário 1 — Força bruta em FTP

FTP transmite usuário e senha em texto claro e, por padrão, não limita tentativas. É o alvo clássico para força bruta.

```bash
medusa -h 192.168.56.101 -U wordlists/usuarios.txt -P wordlists/senhas.txt -M ftp -t 6 -e ns -f
```

| Opção | Função |
|---|---|
| `-h` | Alvo |
| `-U` / `-P` | Arquivo de usuários / de senhas |
| `-M ftp` | Módulo do serviço |
| `-t 6` | 6 tentativas em paralelo |
| `-e ns` | Testa também senha vazia (`n`) e senha igual ao usuário (`s`) |
| `-f` | Para no primeiro acerto |

**Saída obtida:**

```text
<cole aqui as linhas ACCOUNT FOUND do Medusa>
```

**Validação do acesso:**

```bash
ftp 192.168.56.101
# usuário e senha encontrados
ftp> ls
ftp> bye
```

```text
<cole aqui a sessão FTP com "230 Login successful">
```

📸 *Prints: `images/04-ftp-medusa.png`, `images/05-ftp-login.png`*

---

## 3. Cenário 2 — Formulário web (DVWA)

### 3.1 Entender o formulário antes de atacar

No navegador, abra `http://192.168.56.101/dvwa/login.php`, pressione **F12 → Rede**, tente um login errado e observe a requisição:

- **Método:** `POST`
- **Campos:** `username`, `password`, `Login=Login`
- **Mensagem de falha:** `Login failed`

Essas três informações viram os parâmetros do Medusa.

📸 *Print: `images/06-dvwa-devtools.png`*

### 3.2 Ataque

```bash
medusa -h 192.168.56.101 -U wordlists/usuarios-dvwa.txt -P wordlists/senhas-dvwa.txt \
  -M web-form \
  -m FORM:"dvwa/login.php" \
  -m FORM-DATA:"post?username=&password=&Login=Login" \
  -m DENY-SIGNAL:"Login failed" \
  -t 4
```

| Opção | Função |
|---|---|
| `-M web-form` | Módulo para formulários HTML (GET/POST) |
| `FORM` | Caminho do formulário |
| `FORM-DATA` | `método?campo_usuário=&campo_senha=&outros`. O Medusa preenche o 1º campo com o usuário e o 2º com a senha |
| `DENY-SIGNAL` | Texto que indica falha. Se ele **não** aparece na resposta, a tentativa é marcada como sucesso |

**Saída obtida:**

```text
<cole aqui a saída do Medusa>
```

**Validação:** login manual no navegador com a credencial encontrada.

📸 *Prints: `images/07-dvwa-medusa.png`, `images/08-dvwa-logado.png`*

### 3.3 (Opcional) Página "Brute Force" do DVWA

Depois de logado, com **DVWA Security = low**, a página `vulnerabilities/brute/` recebe usuário e senha por **GET** e exige o cookie de sessão:

```bash
./scripts/03b_dvwa_brute_page.sh 192.168.56.101 <PHPSESSID>
```

---

## 4. Cenário 3 — SMB: enumeração + password spraying

### 4.1 Enumeração de usuários

Password spraying só funciona se o atacante souber **quais usuários existem**. O Samba do Metasploitable 2 aceita *sessão nula* (conexão sem credenciais) e entrega a lista:

```bash
enum4linux -U 192.168.56.101
```

```text
<cole aqui os usuários listados>
```

📸 *Print: `images/09-enum4linux.png`*

### 4.2 Spraying

Em vez de testar muitas senhas contra uma conta (o que dispara bloqueio), testa-se **uma senha comum contra todas as contas**, com pausa entre as rodadas:

```bash
medusa -h 192.168.56.101 -U wordlists/usuarios.txt -p 'msfadmin' -M smbnt -t 1
```

O script `04_smb_enum_spray.sh` repete isso para cada senha de `wordlists/spray.txt`, com 5 segundos de intervalo.

**Saída obtida:**

```text
<cole aqui a saída do Medusa>
```

**Validação:**

```bash
smbclient -L //192.168.56.101 -U <usuário_encontrado>
```

```text
<cole aqui a listagem de compartilhamentos>
```

📸 *Prints: `images/10-smb-spray.png`, `images/11-smbclient.png`*

---

## 📊 Resultados

| # | Serviço | Técnica | Credencial encontrada | Tentativas / tempo | Validado? |
|---|---|---|---|---|---|
| 1 | FTP (21) | Força bruta | _preencher_ | _preencher_ | ✅ / ❌ |
| 2 | HTTP (80) — DVWA | Força bruta em formulário | _preencher_ | _preencher_ | ✅ / ❌ |
| 3 | SMB (139/445) | Enumeração + spraying | _preencher_ | _preencher_ | ✅ / ❌ |

---

## 🛡️ Mitigação

Cada falha explorada, com a defesa e a referência que a sustenta:

| Falha observada | Defesa | Referência |
|---|---|---|
| Senhas padrão de fábrica (`msfadmin`, `admin/password`) | Trocar todas as credenciais padrão antes de pôr o sistema em produção | CIS Controls v8 — 4.7 (gerenciar contas padrão) |
| Tentativas ilimitadas em FTP, Web e SMB | Limitar a taxa de tentativas por conta e por IP (atraso progressivo, bloqueio temporário, Fail2ban) | NIST SP 800-63B (rate limiting); OWASP WSTG-ATHN-03 |
| Senhas fracas e comuns | Exigir comprimento mínimo e **bloquear senhas que constam em listas de vazamento**, em vez de regras de "maiúscula + símbolo" | NIST SP 800-63B |
| Só senha como fator | MFA, prioritariamente em acesso remoto e contas administrativas | CIS Controls v8 — 6.3, 6.4, 6.5 |
| FTP em texto claro | Desativar FTP; usar SFTP ou FTPS | CIS Controls v8 — 3.10 (criptografar dados em trânsito) |
| Sessão nula no SMB revela usuários | Desativar acesso anônimo (`restrict anonymous = 2` no Samba), desativar SMBv1 | CIS Benchmarks; MITRE ATT&CK M1028 |
| Serviços expostos sem necessidade | Fechar portas não usadas, segmentar a rede, firewall | CIS Controls v8 — 4.4, 4.8, 12 |
| Formulário sem proteção contra automação | Token anti-CSRF por requisição, CAPTCHA após N falhas, mensagem de erro genérica | OWASP ASVS (V2 / Autenticação) |
| Ataque passou despercebido | Centralizar logs de autenticação e alertar sobre muitas falhas de um IP ou uma senha testada em muitas contas | CIS Controls v8 — 8.2, 8.11 |

**Detecção do spraying:** o sinal não é "muitas falhas numa conta" (isso o spraying evita), e sim **muitas contas diferentes falhando a partir da mesma origem num intervalo curto**. Regras de alerta só por conta não pegam esse padrão.

---

## 💡 Aprendizados e armadilhas

- **`-M http` não é formulário.** O módulo `http` do Medusa faz HTTP Basic Auth. Para formulário HTML o certo é `-M web-form`, com `FORM-DATA` e `DENY-SIGNAL`. Vários tutoriais copiam a sintaxe do Hydra (`^USER^`, `F=`), que o Medusa não reconhece.
- **O `DENY-SIGNAL` decide tudo.** Se o texto estiver errado (maiúsculas, acento, espaço), toda tentativa aparece como sucesso. Antes de rodar, confira a mensagem real de falha no navegador.
- **O DVWA do Metasploitable 2 é antigo.** Seu login não tem token anti-CSRF. Nas versões novas do DVWA, cada carregamento da página gera um `user_token`, e o Medusa sozinho não consegue reenviá-lo; isso por si só já é uma defesa contra automação simples.
- **Spraying é lento de propósito.** Rodar com muitas threads anula a vantagem da técnica e se parece com força bruta comum nos logs.
- **Enumeração é a falha que habilita o resto.** Sem a sessão nula do SMB, o atacante teria de adivinhar os nomes de usuário também.

_<Acrescente aqui suas reflexões: o que deu errado, quanto tempo levou, o que surpreendeu.>_

---

## 📚 Referências

- [Medusa — repositório oficial (jmk-foofus)](https://github.com/jmk-foofus/medusa)
- [Kali Tools — Medusa](https://www.kali.org/tools/medusa/)
- [MITRE ATT&CK — T1110 Brute Force](https://attack.mitre.org/techniques/T1110/)
- [NIST SP 800-63B — Digital Identity Guidelines: Authentication](https://pages.nist.gov/800-63-4/sp800-63b.html)
- [OWASP — Testing for Weak Lock Out Mechanism (WSTG-ATHN-03)](https://owasp.org/www-project-web-security-testing-guide/)
- [CIS Critical Security Controls v8](https://www.cisecurity.org/controls)
- [Metasploitable 2 — Exploitability Guide (Rapid7)](https://docs.rapid7.com/metasploit/metasploitable-2-exploitability-guide/)
- [DVWA — Damn Vulnerable Web Application](https://github.com/digininja/DVWA)

---

**Autor:** Luiz — Bootcamp Santander Cibersegurança 2026 (DIO)
