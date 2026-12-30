[English](README.md) | [Português (Brasil)](README.pt-BR.md)

# AloneOffice

O AloneOffice é uma suíte de escritório livre de código aberto (FOSS) e auto-hospedável, criada para pessoas que trabalham sozinhas e não precisam de edição colaborativa.

O AloneOffice é baseado no [Euro-Office](https://github.com/Euro-Office/DocumentServer), mantendo seu motor e recursos de edição para documentos, planilhas, apresentações e arquivos PDF. A principal diferença é que o AloneOffice remove os recursos de edição colaborativa e a infraestrutura de servidor que uma configuração para usuário único não precisa, em troca de um consumo de recursos muito menor no servidor.

## Por que o AloneOffice?

Auto-hospedar uma suíte de escritório muitas vezes significa escolher entre:

1. Uma das suítes de escritório FOSS consolidadas (como Collabora ou ONLYOFFICE/Euro-Office), que oferecem os recursos de edição, a compatibilidade de formatos de arquivo e a experiência no navegador que as pessoas esperam. No entanto, essas suítes geralmente são projetadas para permitir que várias pessoas editem o mesmo documento simultaneamente. Isso significa manter infraestrutura para sessões colaborativas, sincronização, filas de mensagens, bancos de dados e outros serviços em segundo plano — mesmo quando o servidor está sendo usado por apenas uma pessoa.
2. Uma alternativa menor ou menos madura que promete ser mais leve, mas muitas vezes traz concessões em estabilidade, compatibilidade de documentos, recursos de edição ou integração com servidores de arquivos (incluindo suporte a WOPI).

Nossa pesquisa sobre suítes de escritório FOSS auto-hospedadas revelou uma lacuna entre essas opções: **um editor de escritório completo e maduro que não precisa carregar no servidor o custo da edição colaborativa simultânea.** O AloneOffice foi construído para preencher essa lacuna.

## Recursos e concessões

O AloneOffice é baseado no Euro-Office, portanto não precisa reinventar os editores de documentos nem sacrificar suas funcionalidades existentes.

| Recurso                                            | AloneOffice              | Collabora Online | OnlyOffice / EuroOffice | [BetterOffice](https://github.com/openooxml/betteroffice) / [CasualOffice](https://github.com/CasualOffice) | [ranuts/document](https://github.com/ranuts/document) |
| -------------------------------------------------- | ------------------------ | ---------------- | ----------------------- | ----------------------------------------------------------------------------------------------------------- | ----------------------------------------------------- |
| Editor consolidado                                 | ✅ (fork do Euro-Office) | ✅                | ✅                       | ❌                                                                                                           | ✅ (fork do OnlyOffice)                                |
| Renderização do editor no navegador                | ✅                        | ❌                | ✅                       | ✅                                                                                                           | ✅                                                     |
| Sem a sobrecarga da edição colaborativa simultânea | ✅                        | ❌                | ❌                       | ❌                                                                                                           | ✅                                                     |
| Integração WOPI                                    | ✅                        | ✅                | ✅                       | ✅                                                                                                           | ❌                                                     |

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

Quando você abre um documento, o servidor de arquivos inicia o AloneOffice no seu navegador e concede acesso ao arquivo. O arquivo é bloqueado no servidor enquanto está sendo editado, evitando modificações conflitantes. O editor em si roda no navegador, e as alterações são salvas de volta no servidor de arquivos original. Isso evita que o servidor precise renderizar e transmitir cada ação de edição.

Essa divisão de responsabilidades mantém o sistema simples:

- **Servidor de arquivos:** gerencia os arquivos, a autenticação, as permissões e o armazenamento.
- **AloneOffice:** fornece os aplicativos de escritório e o processamento de documentos.
- **Navegador:** executa a interface de edição e cuida da interação com o documento.

### Integração com servidores de arquivos

O [**OpenCloud**](https://opencloud.eu/) é o ponto de partida recomendado para uma configuração auto-hospedada leve. Para implantações onde minimizar a sobrecarga do servidor é prioridade, a arquitetura minimalista e a integração WOPI do OpenCloud combinam melhor com o AloneOffice. Essa combinação foi testada.

O **Nextcloud** também é compatível por meio da integração existente `eurooffice-nextcloud`, que utiliza a API do Document Server e autenticação JWT em vez de WOPI.

## Uma arquitetura de servidor mais leve

A arquitetura original do Euro-Office depende de serviços externos como PostgreSQL, RabbitMQ e Redis, além de vários processos em segundo plano. O AloneOffice substitui os componentes relevantes de banco de dados e filas por implementações em memória e no próprio processo, consolidando o runtime principal em um único processo DocService em Node.js.

A conversão de documentos é feita pelo motor de documentos existente e acionada sob demanda.

Isso elimina a necessidade de operar vários serviços separados apenas para fornecer uma sessão de edição individual.

## Primeiros passos

Os arquivos Docker Compose prontos para uso estão disponíveis em [`compose-files/`](compose-files/):

- **Geral ([`compose-files/generic.yml`](compose-files/generic.yml)):** Configuração standalone em container único do AloneOffice para qualquer host Docker, com variáveis WOPI/JWT configuráveis e pasta `/custom-fonts`. Veja [Instalação geral](docs/TUTORIALS.md#tutorial-1-general-installation-docker-compose).
- **OpenCloud ([`compose-files/opencloud/`](compose-files/opencloud/)):** Configuração em dois apps para ReCasaOS / Docker Compose (`aloneoffice.yml` + `opencloud.yml`) com descoberta WOPI automática, CSP, criação de novos arquivos (`+ New`) e rede compartilhada. Veja [ReCasaOS + OpenCloud](docs/TUTORIALS.md#tutorial-2-recasaos--opencloud-wopi).
- **Nextcloud ([`compose-files/nextcloud.yml`](compose-files/nextcloud.yml)):** Stack completa para ReCasaOS / Docker Compose com Nextcloud, PostgreSQL, Redis, proxy reverso Apache `/eurooffice/` e AloneOffice integrados via autenticação JWT. Veja [ReCasaOS + Nextcloud](docs/TUTORIALS.md#tutorial-3-recasaos--nextcloud-eurooffice-nextcloud).

Para instruções completas de instalação e integração, consulte os [Tutoriais de instalação](docs/TUTORIALS.md).

## Resultados de desempenho

Medições iniciais comparando a implementação atual do AloneOffice com a linha de base original (upstream) do Euro-Office:

| Métrica                    | Referência Euro-Office |       AloneOffice |
| -------------------------- | ---------------------: | ----------------: |
| Uso de RAM em ociosidade   |                \~1 GiB | **\~140–165 MiB** |
| Processos em execução      |                \~204 |          **\~25** |
| Tamanho da imagem Docker   |           9,28–12,7 GB |       **3,77 GB** |
| PostgreSQL externo         |            Obrigatório |    **Dispensado** |
| RabbitMQ externo           |            Obrigatório |    **Dispensado** |
| Redis externo              |            Obrigatório |    **Dispensado** |

Neste ambiente de teste, o AloneOffice usa aproximadamente **84–86% menos RAM em ociosidade** do que a referência original medida.

Essas são medições da build e do ambiente de teste atuais, não requisitos universais de hardware nem garantias de desempenho. O consumo real de recursos depende dos documentos processados, da carga de trabalho e da configuração da implantação.

## Documentação

| Documento                                    | Descrição                                                                                        |
| -------------------------------------------- | ------------------------------------------------------------------------------------------------ |
| [Tutoriais de instalação](docs/TUTORIALS.md) | Instalação e integração com OpenCloud, Nextcloud e Ubuntu/Debian direto no servidor (bare-metal). |
| [Arquitetura](docs/ARCHITECTURE.md)          | Visão técnica do runtime simplificado.                                                           |
| [Guia de rebase](docs/REBASE_GUIDE.md)       | Manutenção do fork e incorporação de mudanças do upstream.                                       |
| [Licença e atribuição](LICENSE)              | Licenciamento e créditos aos projetos originais.                                                 |

## Transparência sobre o uso de IA no desenvolvimento

Este é um projeto assistido por IA. O AloneOffice foi desenvolvido principalmente usando o ambiente de desenvolvimento [Antigravity](https://antigravity.google/), do Google, e seus agentes de IA integrados participaram de todo o processo de geração, implementação e modificação da base de código. Como em qualquer projeto de software assistido por IA, por mais que eu tenha realizado testes, o código gerado pode conter erros ou falhas de segurança como qualquer outro software.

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

O arquivo de licença original, os avisos de direitos autorais aplicáveis e as atribuições a terceiros são preservados. As informações de direitos autorais e licenciamento do Euro-Office e de outros contribuidores dos projetos originais continuam aplicáveis às suas respectivas contribuições.

Consulte [LICENSE](LICENSE) para ler o texto completo da licença.
