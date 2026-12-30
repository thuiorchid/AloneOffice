[English](README.md) | [Português (Brasil)](README.pt-BR.md)

# AloneOffice

O AloneOffice é uma suíte-office livre de código aberto (FOSS) e auto-hospedável, criada para pessoas que trabalham sozinhas e não precisam de edição colaborativa.

O AloneOffice é baseado no [Euro-Office](https://github.com/Euro-Office/DocumentServer), herdando seus motores e ferramentas de edição de documentos, planilhas, apresentações e PDFs. A principal diferença é que o AloneOffice remove os recursos e a infraestrutura de edição colaborativa que um ambiente de usuário único não precisa, em troca de um consumo muito menor de recursos no servidor.

## Por que o AloneOffice?

Auto-hospedar uma suíte de escritório muitas vezes significa escolher entre:

1. Uma das suítes de escritório FOSS consolidadas (como Collabora ou ONLYOFFICE/Euro-Office), que oferecem os recursos de edição, a compatibilidade de formatos de arquivo e a experiência no navegador que as pessoas esperam. No entanto, essas suítes geralmente são projetadas para permitir que várias pessoas editem um documento simultâneamente. Isso significa manter uma infraestrutura complexa de colaboração, sincronização, mensagens, bancos de dados e outros serviços em segundo plano, mesmo quando o servidor é usado por uma única pessoa.
2. Uma alternativa menor ou menos madura que promete ser mais leve, mas que muitas vezes peca em estabilidade, compatibilidade de documentos, recursos de edição ou integração com servidores de arquivos (suporte a WOPI).

Nossa pesquisa sobre suítes de escritório FOSS auto-hospedadas revelou uma lacuna entre essas opções: **um editor de escritório completo e maduro que não precise carregar no servidor o custo da edição colaborativa simultânea.** O AloneOffice foi criado para preencher essa lacuna.

## Recursos e concessões

Como o AloneOffice é baseado no Euro-Office, ele não precisa reinventar os editores de documentos nem sacrificar as funcionalidades existentes.

| qualidades                                                   | AloneOffice             | Collabora Online | OnluOffice / EuroOffice | [BetterOffice](https://github.com/openooxml/betteroffice) / [CasualOffice](https://github.com/CasualOffice) | [ranuts/document](https://github.com/ranuts/document) |
| -------------------------------------------------- | ----------------------- | ---------------- | ----------- | ----------------------------------------------------------------------------------------------------------- | ----------------------------------------------------- |
| editor/engine de boa qualidade                            | ✅ (fork do Euro-Office) | ✅                | ✅           | ❌ constroem a própria engine / editor                                                                                                           | ✅ (fork do OnlyOffice)                                |
| Renderização do editor no navegador                | ✅                       | ❌                | ✅           | ✅                                                                                                           | ✅                                                     |
| Sem a sobrecarga da edição colaborativa simultânea | ✅                       | ❌                | ❌           | ❌                                                                                                           | ✅                                                     |
| Integração WOPI                                    | ✅                       | ✅                | ✅           | ✅                                                                                                           | ❌                                                     |                                                                                                                                             |

### Aplicativos e formatos compatíveis

O AloneOffice mantém os aplicativos de escritório fornecidos pelo Euro-Office:

| Aplicativo        | Formatos de arquivo                                  |
| ----------------- | ---------------------------------------------------- |
| **Documentos**    | `.docx`, `.odt`, `.doc`                              |
| **Planilhas**     | `.xlsx`, `.ods`, `.xls`, `.csv`                      |
| **Apresentações** | `.pptx`, `.odp`, `.ppt`                              |
| **PDF**           | Visualização e funcionalidades de edição compatíveis |

## Visão geral da arquitetura

O AloneOffice se integra a um servidor de arquivos já existente. Ele não substitui seu gerenciador de arquivos, sistema de autenticação ou armazenamento.

Quando você abre um documento, o servidor de arquivos inicia o AloneOffice no seu navegador e concede a ele acesso ao arquivo. O arquivo é bloqueado no servidor durante a edição, o que evita modificações conflitantes. O editor em si é executado no navegador, e as alterações são salvas de volta no servidor de arquivos original. Com isso, o servidor não precisa renderizar e transmitir cada ação de edição.

```mermaid
flowchart LR
    User["Usuário"] -->|"Abre um documento"| FileServer["Servidor de arquivos<br/>Autenticação, permissões e armazenamento"]
    FileServer -->|"Inicia o editor e gerencia o bloqueio do arquivo"| Browser["Navegador<br/>Editor AloneOffice"]
    Browser <-->|"WOPI / API de integração"| DocService["AloneOffice<br/>DocService em Node.js"]
    DocService -->|"Conversão sob demanda"| X2T["Motor de documentos<br/>(x2t)"]
```

Essa divisão de responsabilidades mantém o sistema simples:

- **Servidor de arquivos:** é responsável pelos arquivos, pela autenticação, pelas permissões e pelo armazenamento.
- **AloneOffice:** fornece os aplicativos de escritório e o processamento de documentos.
- **Navegador:** executa a interface de edição e cuida da interação com o documento.

### Integração com servidores de arquivos

O [**OpenCloud**](https://opencloud.eu/) é o ponto de partida recomendado para um ambiente auto-hospedado leve. Em implantações nas quais reduzir o consumo do servidor é prioridade, a arquitetura minimalista e a integração WOPI do OpenCloud o tornam uma opção mais adequada ao AloneOffice. Essa combinação foi testada.

O **Nextcloud** também é compatível por meio da integração existente `eurooffice-nextcloud`, que usa a API do Document Server e autenticação JWT em vez de WOPI.

## Uma arquitetura de servidor mais leve

A arquitetura original do Euro-Office depende de serviços externos como PostgreSQL, RabbitMQ e Redis, além de vários processos em segundo plano. O AloneOffice substitui os componentes correspondentes de banco de dados e filas por implementações em memória e dentro do próprio processo, consolidando o runtime principal em um único processo DocService em Node.js.

A conversão de documentos é feita pelo motor de documentos existente, acionado quando necessário.

Isso elimina a necessidade de operar vários serviços separados apenas para oferecer uma sessão de edição individual.

## Resultados de desempenho

Medições iniciais comparando a implementação atual do AloneOffice com a versão de referência original (upstream) do Euro-Office:

| Métrica                   | Referência Euro-Office |       AloneOffice |
| ------------------------- | ---------------------: | ----------------: |
| Uso de RAM em ociosidade  |                \~1 GiB | **\~140–165 MiB** |
| IDs de processos em execução |               \~204 |          **\~25** |
| Tamanho da imagem Docker  |           9,28–12,7 GB |       **3,77 GB** |
| PostgreSQL externo        |            Obrigatório |    **Dispensado** |
| RabbitMQ externo          |            Obrigatório |    **Dispensado** |
| Redis externo             |            Obrigatório |    **Dispensado** |

Neste ambiente de teste, o AloneOffice usa aproximadamente **84–86% menos RAM em ociosidade** do que a referência original medida.

Essas medições foram feitas com o build e o ambiente de teste atuais. Elas não representam requisitos universais de hardware nem garantias de desempenho. O consumo real de recursos depende dos documentos processados, da carga de trabalho e da configuração da implantação.

## Primeiros passos

A maneira mais fácil de implantar o AloneOffice é com o Docker Compose.

```bash
cp docker-compose.yml compose.yml
```

Configure as variáveis de ambiente necessárias, especialmente as origens autorizadas a incorporar o editor (`WOPI_FRAME_ANCESTORS`) e, quando aplicável, as configurações de autenticação.

Faça o build e inicie o serviço:

```bash
docker compose up -d --build
```

Verifique se ele está funcionando corretamente:

```bash
curl -sf http://localhost:8080/healthcheck
```

Para instruções completas de instalação e integração, consulte os [Tutoriais de instalação](docs/TUTORIALS.md).

## Documentação

| Documento                                    | Descrição                                                                                |
| -------------------------------------------- | ---------------------------------------------------------------------------------------- |
| [Tutoriais de instalação](docs/TUTORIALS.md) | Instalação e integração com OpenCloud, Nextcloud e Ubuntu/Debian direto no servidor (bare-metal). |
| [Arquitetura](docs/ARCHITECTURE.md)          | Visão técnica do runtime simplificado.                                                   |
| [Guia de rebase](docs/REBASE_GUIDE.md)       | Manutenção do fork e incorporação de mudanças do upstream.                               |
| [Licença e atribuição](LICENSE)              | Licenciamento e créditos aos projetos originais.                                         |

## Transparência sobre o uso de IA no desenvolvimento

Este é um projeto desenvolvido com auxílio de IA. O AloneOffice foi desenvolvido principalmente com o ambiente de desenvolvimento [Antigravity](https://antigravity.google/), do Google, cujos agentes de IA integrados participaram de todo o processo de geração, implementação e modificação da base de código. Como em qualquer projeto de software assistido por IA, e por mais que eu tenha feito testes, o código gerado pode conter erros ou falhas de segurança, como qualquer outro software.

## Origem e licenciamento

O AloneOffice é um fork modificado do [Euro-Office](https://github.com/Euro-Office/DocumentServer), baseado no **Euro-Office 9.4.0**.

As modificações começaram em **29 de dezembro de 2026**. As principais mudanças incluem:

- Remoção do modelo de edição colaborativa simultânea em favor de sessões de edição individuais.
- Substituição da infraestrutura externa de banco de dados e filas de mensagens correspondente por implementações em memória.
- Consolidação do runtime principal em um único processo DocService em Node.js.
- Simplificação da conversão de documentos e do processamento em segundo plano.
- Redução do consumo de recursos em ociosidade e da complexidade de implantação.
- Mudança da marca do aplicativo para AloneOffice.

O AloneOffice não é uma versão oficial do Euro-Office e não é afiliado nem endossado pelos mantenedores do Euro-Office.

### Licença

O AloneOffice é distribuído sob a **GNU Affero General Public License v3.0 (AGPL-3.0)**, mantendo a licença do projeto original, o Euro-Office.

O arquivo de licença original, os avisos de direitos autorais aplicáveis e as atribuições a terceiros são preservados. As informações de direitos autorais e licenciamento do Euro-Office e de outros contribuidores dos projetos originais continuam válidas para suas respectivas contribuições.

Consulte o arquivo [LICENSE](LICENSE) para ler o texto completo da licença.
