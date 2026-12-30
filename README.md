

[English](README.md) | [Português (Brasil)](README.pt-BR.md)

# AloneOffice

AloneOffice is a free and open-source, self-hosted office suite designed for people who work on their own and don't need collaborative editing.

AloneOffice is based on [Euro-Office](https://github.com/Euro-Office/DocumentServer), retaining its engine and features for editing applications for documents, spreadsheets, presentations and PDF files. The main difference is that AloneOffice removes the collaborative editing features and infrastructure that a single-user setup does not need, in exchange for a much lighter server footprint.

## Why AloneOffice?

Self-hosting an office suite often means choosing between:

1. One of the established FOSS office suites (such as Collabora or ONLYOFFICE/Euro-Office), which provide the editing features, file-format compatibility and browser experience people expect. However, these suites are generally designed to support multiple people editing the same document simultaneously. That means maintaining infrastructure for collaborative sessions, synchronization, message queues, databases and other background services — even when the server is only being used by one person.
2. A smaller or less mature alternative that promises a lighter footprint but often comes with trade-offs in stability, document compatibility, editing features or integration with file servers (including WOPI support).

Our research into self-hosted FOSS office suites exposed a gap between these options: **a full-featured, mature office editor that does not need to carry the server-side overhead of simultaneous collaborative editing.** AloneOffice is built to fill that gap.

## Features and trade-offs

AloneOffice is based on Euro-Office, so it does not need to reinvent its document editors or sacrifice their existing functionality.

| Capability                                     | AloneOffice             | Collabora Online | OnlyOffice / EuroOffice | [BetterOffice](https://github.com/openooxml/betteroffice) / [CasualOffice](https://github.com/CasualOffice) | [ranuts/document](https://github.com/ranuts/document) |
| ---------------------------------------------- | ----------------------- | ---------------- | ----------- | ----------------------------------------------------------------------------------------------------------- | ----------------------------------------------------- |
| Well-established editor                        | ✅ (fork of Euro-Office) | ✅                | ✅           | ❌                                                                                                           | ✅ (fork of OnlyOffice)                                |
| Browser-side editor rendering                  | ✅                       | ❌                | ✅           | ✅                                                                                                         | ✅                                                     |
| No simultaneous collaborative editing overhead | ✅                       | ❌                | ❌           | ❌                                                                                                           | ✅                                                     |
| WOPI integration                               | ✅                       | ✅                | ✅           | ✅                                                                                                           | ❌                                                     |                                                                                                                                            |

### Supported applications and formats

AloneOffice retains the office applications provided by Euro-Office:

| Application       | File formats                                |
| ----------------- | ------------------------------------------- |
| **Documents**     | `.docx`, `.odt`, `.doc`                     |
| **Spreadsheets**  | `.xlsx`, `.ods`, `.xls`, `.csv`             |
| **Presentations** | `.pptx`, `.odp`, `.ppt`                     |
| **PDF**           | Viewing and supported editing functionality |

## Architecture overview

AloneOffice integrates with an existing file server. It does not replace your file manager, authentication system or file storage.

When you open a document, the file server launches AloneOffice in your browser and grants it access to the file. The file is locked server-side while it is being edited, preventing conflicting modifications. The editor itself runs in the browser, and changes are saved back to the original file server. This avoids requiring the server to render and transmit every editing action.

This division of responsibilities keeps the system straightforward:

- **File server:** Owns the files, authentication, permissions and storage.
- **AloneOffice:** Provides the office applications and document processing.
- **Browser:** Runs the editing interface and handles document interaction.

### File server integration

[**OpenCloud**](https://opencloud.eu/) is the recommended starting point for a lightweight self-hosted setup. For deployments where minimizing server overhead is a priority, OpenCloud's minimalist architecture and WOPI integration make it a closer fit for AloneOffice. This combination has been tested.

**Nextcloud** is also supported through the existing `eurooffice-nextcloud` integration, which uses the Document Server API and JWT authentication rather than WOPI.

## A lighter server architecture

The upstream Euro-Office architecture relies on external services such as PostgreSQL, RabbitMQ and Redis, along with multiple background processes. AloneOffice replaces the relevant database and queue components with in-memory and in-process implementations, consolidating the main runtime into a single Node.js DocService process.

Document conversion is handled by the existing document engine and invoked when needed.

This removes the need to operate several separate services just to provide an individual editing session.

## Getting started

Ready-to-use Docker Compose configurations are available in [`compose-files/`](compose-files/):

- **General ([`compose-files/generic.yml`](compose-files/generic.yml)):** Standalone single-container AloneOffice setup for any Docker host, with configurable WOPI/JWT settings and `/custom-fonts` mounting. See [General Installation](docs/TUTORIALS.md#tutorial-1-general-installation-docker-compose).
- **OpenCloud ([`compose-files/opencloud/`](compose-files/opencloud/)):** Two-app ReCasaOS / Docker Compose setup (`aloneoffice.yml` + `opencloud.yml`) with automatic WOPI discovery, CSP, `+ New` file creation templates, and shared bridge networking. See [ReCasaOS + OpenCloud](docs/TUTORIALS.md#tutorial-2-recasaos--opencloud-wopi).
- **Nextcloud ([`compose-files/nextcloud.yml`](compose-files/nextcloud.yml)):** All-in-one ReCasaOS / Docker Compose stack bundling Nextcloud, PostgreSQL, Redis, an Apache `/eurooffice/` reverse proxy, and AloneOffice configured with shared JWT authentication. See [ReCasaOS + Nextcloud](docs/TUTORIALS.md#tutorial-3-recasaos--nextcloud-eurooffice-nextcloud).

For complete installation and integration instructions, see the [Setup Tutorials](docs/TUTORIALS.md).


## Performance results

Initial measurements comparing the current AloneOffice implementation with the Euro-Office upstream baseline:

| Metric              | Euro-Office baseline |       AloneOffice |
| ------------------- | -------------------: | ----------------: |
| Idle RAM usage      |              \~1 GiB | **\~140–165 MiB** |
| Runtime process IDs |                \~204 |          **\~25** |
| Docker image size   |         9.28–12.7 GB |       **3.77 GB** |
| External PostgreSQL |             Required |  **Not required** |
| External RabbitMQ   |             Required |  **Not required** |
| External Redis      |             Required |  **Not required** |

In this test environment, AloneOffice uses approximately **84–86% less RAM while idle** than the measured upstream baseline.

These are measurements from the current build and test environment, not universal hardware requirements or performance guarantees. Actual resource consumption depends on the documents being processed, workload and deployment configuration.


## Documentation

| Document                             | Description                                                                          |
| ------------------------------------ | ------------------------------------------------------------------------------------ |
| [Setup Tutorials](docs/TUTORIALS.md) | Installation and integration with OpenCloud, Nextcloud and bare-metal Ubuntu/Debian. |
| [Architecture](docs/ARCHITECTURE.md) | Technical overview of the simplified runtime.                                        |
| [Rebase Guide](docs/REBASE_GUIDE.md) | Maintaining the fork and incorporating upstream changes.                             |
| [License & Attribution](LICENSE)     | Licensing and upstream acknowledgements.                                             |

## Development transparency of AI usage

This is an AI-assisted project. AloneOffice was mainly developed using Google's [Antigravity](https://antigravity.google/) development environment and its integrated AI agents participated throught the process of generation, implementation and modification of the codebase. As with any AI-assisted software project, as much as i have ran tests, generated code may contain mistakes or security issues as any other software.

## Origin and licensing

AloneOffice is a modified fork of [Euro-Office](https://github.com/Euro-Office/DocumentServer), based on **Euro-Office 9.4.0**.

Modifications began on **December 29, 2026**. The main changes include:

- Removing the simultaneous collaborative editing model in favor of individual editing sessions.
- Replacing the relevant external database and message-queue infrastructure with in-memory implementations.
- Consolidating the main runtime into a single Node.js DocService process.
- Simplifying document conversion and background processing.
- Reducing idle resource consumption and deployment complexity.
- Rebranding the application as AloneOffice.

AloneOffice is not an official Euro-Office release and is not affiliated with or endorsed by the Euro-Office maintainers.

### License

AloneOffice is distributed under the **GNU Affero General Public License v3.0 (AGPL-3.0)**, retaining the license of its Euro-Office upstream.

The original license file, applicable copyright notices and third-party attributions are preserved. Copyright and licensing information belonging to Euro-Office and other upstream contributors remains applicable to their respective contributions.

See [LICENSE](LICENSE) for the full license text.

