#import "@local/template:0.1.0": *

#show: doc => template(
  title: [Fleet Management],
  subtitle: [Architecture & Project Structure],
  description: [
    OpenRemote custom project implementing fleet management with
    automatic data ingestion from Teltonika Telematics devices.
  ],
  author: [Luc Oerlemans],
  version: "1.0",
  accent: rgb("#3a6b8a"),
  show-table-of-contents: true,
  heading-pagebreak: true,
  doc
)

= Overview

Fleet Management is an #link("https://openremote.io", [OpenRemote]) custom project that turns an OpenRemote IoT platform deployment into a live vehicle tracking and fleet management system. It integrates with #link("https://teltonika-gps.com", [Teltonika Telematics]) GPS/IoT devices over MQTT, automatically ingesting telemetry (location, speed, ignition state, odometer, and arbitrary device I/O elements) into a persistent asset model.

The project ships as a multi-service Docker stack. Custom Java extensions plug into the OpenRemote manager at runtime; two frontend applications (Lit Web Components and React 19) provide the operator UI. Code generation bridges the Java model to type-safe TypeScript interfaces so that the frontend never drifts out of sync with the backend.

== Key Facts

#table(
  columns: (auto, 1fr),
  stroke: 0.5pt,
  [*Property*], [*Value*],
  [OpenRemote version], [`1.15.1`],
  [Java version], [`21`],
  [Build tool], [`Gradle 9.1`],
  [Frontend package manager], [`Yarn 4.12.0`],
  [License], [GPL-AGPL],
  [Docker Hub org], [`pankalog`],
  [Versioning], [Axion Release (Git tags, `V`-prefix)],
)

= Repository Layout

The repository follows the standard OpenRemote custom-project layout. Java modules live at the root alongside the UI workspace and deployment configuration.

```
fleet-management/
├── model/           Java: shared data models and custom asset types
├── agent/           Java: agent integrations for Teltonika telematics
├── manager/         Java: custom manager extensions (TeltonikaMQTTHandler)
├── model-util/      TypeScript code generation utilities
├── setup/           Deployment setup helpers
├── ui/
│   ├── app/
│   │   ├── custom/        Lit Web Components app (Webpack)
│   │   └── custom-react/  React 19 app (RSPack)
│   └── component/
│       ├── model/         Auto-generated TypeScript models
│       └── rest/          Auto-generated REST API client stubs
├── deployment/      Docker deployment artefacts
│   ├── Dockerfile
│   ├── manager/
│   │   ├── app/           UI files & manager_config.json
│   │   ├── fleet/         FMC003.json (device parameter definitions)
│   │   ├── provisioning/  JSON asset definitions
│   │   └── consoleappconfig/
│   └── map/
│       └── mapsettings.json
├── test/            JUnit + Groovy integration test suite
├── build.gradle
├── project.gradle
├── settings.gradle
├── gradle.properties
├── docker-compose.yml
├── docker-compose-test.yml
└── .github/workflows/
    ├── ci_cd.yml
    └── publish-release.yml
```

== Module Responsibilities

The `model` module is the shared contract between the backend and the frontend. It defines all custom asset types, value types, and the Teltonika parameter model. Nothing in `agent` or `manager` defines domain types; they import from `model` instead.

The `manager` module contains `TeltonikaMQTTHandler`, the central integration class. It registers itself with the OpenRemote MQTT broker, receives Teltonika device payloads, and drives the asset lifecycle.

The `model-util` module runs `typescript-generator-core` during the build to emit TypeScript interfaces from Java classes. The generated output lands in `ui/component/model/` and `ui/component/rest/`, which both frontend apps consume.

= Technology Stack

== Backend

#table(
  columns: (auto, auto, 1fr),
  stroke: 0.5pt,
  [*Technology*], [*Version*], [*Role*],
  [Java], [`21`], [Primary backend language],
  [OpenRemote Framework], [`1.15.1`], [IoT platform base: asset model, rules, MQTT broker, REST API],
  [Gradle], [`9.1`], [Multi-module build, code generation, Docker artefact prep],
  [PostgreSQL], [OpenRemote image], [Persistent storage for assets and datapoints],
  [MQTT / ActiveMQ Artemis], [Bundled with OR], [Message broker for device communication],
  [Jackson], [`2.20.1`], [JSON serialisation / deserialisation],
  [JUnit + Groovy], [—], [Integration and unit testing],
)

== Frontend

#table(
  columns: (auto, auto, 1fr),
  stroke: 0.5pt,
  [*Technology*], [*Version*], [*Role*],
  [TypeScript], [`5+`], [Primary frontend language],
  [Lit Web Components], [—], [Operator UI (`custom` app, Webpack)],
  [React], [`19`], [Alternative operator UI (`custom-react` app, RSPack)],
  [Yarn], [`4.12.0`], [Monorepo package manager (workspaces)],
  [Axios], [`1.13.2`], [HTTP client for REST API calls],
  [typescript-generator-core], [`3.2.1263`], [Java-to-TypeScript model generation],
)

== Infrastructure

#table(
  columns: (auto, 1fr),
  stroke: 0.5pt,
  [*Component*], [*Role*],
  [Docker / Docker Compose], [Container runtime and service orchestration],
  [Docker Buildx], [Multi-platform (amd64 + arm64) image building],
  [HAProxy (`openremote/proxy`)], [TLS termination and reverse proxy],
  [Keycloak (`openremote/keycloak`)], [OAuth2/OIDC identity and access management],
  [Alpine Linux], [Base image for custom Docker images],
  [GitHub Actions], [CI/CD pipeline],
  [Axion Release], [Semantic versioning from Git tags],
)

= System Architecture

The system is a layered IoT stack. External Teltonika GPS devices connect over MQTT (port 8883, TLS). HAProxy terminates TLS and forwards traffic to the OpenRemote manager. Inside the manager, the custom `TeltonikaMQTTHandler` subscribes to device topics and drives all asset operations. The frontend applications talk to the manager exclusively over the REST API.

@system-arch shows the high-level component relationships:

#figure(
  image("diagrams/system-arch.svg"),
  caption: [High-level system architecture.]
) <system-arch>

== Docker Stack

The `docker-compose.yml` defines five services with an explicit dependency chain:

#table(
  columns: (auto, auto, 1fr),
  stroke: 0.5pt,
  [*Service*], [*Image*], [*Role*],
  [`deployment`], [`pankalog/fleet-deployment`], [One-shot init container: populates `deployment-data` volume with custom artefacts],
  [`postgresql`], [`openremote/postgresql`], [Database; initialises schema on first start],
  [`keycloak`], [`openremote/keycloak`], [Identity provider; configures realms and clients],
  [`manager`], [`openremote/manager:1.15.1`], [Core platform with custom extensions loaded from `/deployment/`],
  [`proxy`], [`openremote/proxy`], [HAProxy reverse proxy with Let's Encrypt TLS],
)

The startup sequence is: `deployment` #sym.arrow `postgresql` (healthy) #sym.arrow `keycloak` (healthy) #sym.arrow `manager` (healthy) #sym.arrow `proxy`. The `manager` service mounts both `manager-data` and `deployment-data` volumes, which is how it picks up the fleet extensions and UI files built by the `deployment` container.

Persistent state lives in four named volumes: `deployment-data`, `postgresql-data`, `manager-data`, and `proxy-data`.

=== Key Environment Variables

#table(
  columns: (auto, 1fr),
  stroke: 0.5pt,
  [*Variable*], [*Description*],
  [`OR_ADMIN_PASSWORD`], [Initial admin password (required)],
  [`OR_HOSTNAME`], [Public FQDN of the deployment (required)],
  [`OR_SSL_PORT`], [HTTPS port, defaults to `-1` (standard 443)],
  [`DEPLOYMENT_VERSION`], [Tag of the `pankalog/fleet-deployment` image to pull],
  [`MANAGER_VERSION`], [Tag of the `openremote/manager` image (defaults to `1.15.1`)],
  [`OR_DEV_MODE`], [Set to `true` to enable development mode],
  [`OR_MAP_TILES_PATH`], [Path to an `.mbtiles` file for offline map tiles],
)

= Custom Asset Model

OpenRemote's asset model is extended with four custom asset types. The inheritance tree is: `Asset` #sym.arrow `VehicleAsset` #sym.arrow `CarAsset`. The two Teltonika configuration types are independent of the vehicle hierarchy.

@asset-hierarchy shows the class relationships:

#figure(
  image("diagrams/asset-hierarchy.svg"),
  caption: [Custom asset type inheritance hierarchy.]
) <asset-hierarchy>

== VehicleAsset

`VehicleAsset` is the base class for any vehicle tracked by the platform. All attributes that the Teltonika integration writes to are defined here so that any vehicle subtype is automatically compatible.

#table(
  columns: (auto, auto, 1fr),
  stroke: 0.5pt,
  [*Attribute*], [*Type*], [*Description*],
  [`location`], [`GeoJSONPoint`], [Current GPS position],
  [`IMEI`], [`Text`], [Device IMEI, used as the stable device identifier],
  [`lastContact`], [`Date`], [Timestamp of the most recent payload],
  [`modelNumber`], [`Text`], [Teltonika device model, links to a `TeltonikaModelConfigurationAsset`],
  [`direction`], [`Integer` (°)], [Heading in degrees],
)

== CarAsset

`CarAsset` extends `VehicleAsset` with vehicle metadata and the specific AVL I/O attribute IDs used by the FMC003 device profile.

#table(
  columns: (auto, auto, auto, 1fr),
  stroke: 0.5pt,
  [*Attribute*], [*AVL ID*], [*Type*], [*Description*],
  [`color`], [—], [`ColourRGB`], [Vehicle colour (optional)],
  [`modelYear`], [—], [`Integer`], [Manufacturing year (optional)],
  [`licensePlate`], [—], [`Text`], [Registration plate (optional)],
  [`239`], [239], [`Boolean`], [Ignition on/off],
  [`240`], [240], [`Boolean`], [Movement detected],
  [`16`], [16], [`Double` (m)], [Odometer reading],
  [`sp`], [—], [`Double` (km/h)], [Speed],
  [`alt`], [—], [`Double` (m)], [Altitude],
  [`sat`], [—], [`Double`], [Number of GPS satellites in use],
  [`pr`], [—], [`Double`], [Payload priority (0--2)],
  [`evt`], [—], [`Double`], [AVL event ID that triggered this payload],
)

== TeltonikaConfigurationAsset

A singleton asset that controls integration-wide behaviour. The manager reads this asset on startup and reloads it when attributes change.

#table(
  columns: (auto, auto, 1fr),
  stroke: 0.5pt,
  [*Attribute*], [*Type*], [*Description*],
  [`deviceIMEIWhitelist`], [`Text[]`], [Optional allowlist of IMEI strings; empty means all devices are accepted],
  [`Enabled`], [`Boolean`], [Master switch for the Teltonika integration],
  [`CheckForValidIMEI`], [`Boolean`], [Validate IMEI checksums via the Luhn algorithm before accepting connections],
  [`StorePayloads`], [`Boolean`], [Persist raw payloads to the datapoint service for historical replay],
  [`defaultModelNumber`], [`Text`], [Fallback device model when no model-specific config is found],
  [`command`], [`Text`], [Command string to forward to a connected device],
  [`response`], [`Text`], [Most recent command response received from a device],
)

== TeltonikaModelConfigurationAsset

One asset per Teltonika device model (e.g. FMC003). It maps arbitrary AVL I/O element IDs to human-readable parameter definitions. This is what allows the integration to interpret device-specific telemetry without hardcoded mappings.

#table(
  columns: (auto, auto, 1fr),
  stroke: 0.5pt,
  [*Attribute*], [*Type*], [*Description*],
  [`modelNumber`], [`Text`], [Device model identifier, matched against `VehicleAsset.modelNumber`],
  [`TeltonikaParameterData`], [`TeltonikaParameter[]`], [Array of parameter definitions loaded from the device's JSON spec (e.g. `FMC003.json`)],
  [`TeltonikaParameterMap`], [`Map<Integer, TeltonikaParameter>`], [Read-only derived index for O(1) parameter lookup by AVL property ID],
)

= Teltonika MQTT Integration

The Teltonika integration is the core value-add of this project. It handles everything from initial device connection through to writing attribute events into the asset model.

== MQTT Topic Structure

All Teltonika communication uses the following topic pattern:

```
{realm}/{clientId}/teltonika/{IMEI}/data      ← device → manager (telemetry)
{realm}/{clientId}/teltonika/{IMEI}/commands  ← manager → device (command forwarding)
```

`{realm}` is the OpenRemote realm name, `{clientId}` is the MQTT client identifier assigned to the device connection, and `{IMEI}` is the 15-digit device IMEI.

== TeltonikaMQTTHandler

`TeltonikaMQTTHandler` extends OpenRemote's `MQTTHandler` base class and is the single entry point for all Teltonika device traffic. It is instantiated by the OpenRemote container and registered as a service extension.

Its responsibilities are:

- *Subscription management*: tracks connected Teltonika devices in a `ConcurrentMap<String, TeltonikaDevice>` keyed by IMEI.
- *Payload parsing*: delegates to `TeltonikaPayloadFactory` to distinguish data payloads from command-response payloads.
- *Asset lifecycle*: on first contact from an unknown IMEI, auto-creates a `CarAsset` whose ID is a UUID derived from the IMEI hash, so re-connections always resolve to the same asset.
- *Attribute updates*: extracts fields from the parsed payload and emits `AttributeEvent` instances via `AssetProcessingService`.
- *State duration tracking*: detects ignition state transitions and calculates trip session durations.
- *Datapoint storage*: optionally persists all telemetry values via `AssetDatapointService` for historical querying.
- *Command forwarding*: publishes manager-side command strings to the device's commands topic.

== Supporting Classes

#table(
  columns: (auto, 1fr),
  stroke: 0.5pt,
  [*Class*], [*Role*],
  [`TeltonikaPayloadFactory`], [Factory that inspects an incoming `ByteBuf` and instantiates either a `TeltonikaDataPayload` or `TeltonikaResponsePayload`],
  [`TeltonikaDataPayload`], [Parses the binary AVL data record: timestamp, GPS fix (lat/lon/alt/speed/heading/satellites), priority, and a variable-length list of I/O elements],
  [`TeltonikaResponsePayload`], [Parses ASCII device command responses],
  [`TeltonikaConfiguration`], [Singleton value object holding the resolved integration configuration, loaded from `TeltonikaConfigurationAsset`],
  [`TeltonikaConfigurationFactory`], [Reads `TeltonikaConfigurationAsset` from `AssetStorageService` and constructs a `TeltonikaConfiguration`],
  [`TeltonikaParameterData`], [Represents a single AVL I/O parameter definition (ID, name, units, multiplier)],
  [`IMEIValidator`], [Validates IMEI checksums using a Luhn algorithm variant; used when `CheckForValidIMEI` is enabled],
)

== Data Flow

@mqtt-flow shows the end-to-end path a telemetry payload takes from device to stored asset attribute:

#figure(
  image("diagrams/mqtt-flow.svg"),
  caption: [MQTT telemetry ingestion data flow.]
) <mqtt-flow>

= Type-Safe Frontend Integration

The build pipeline generates TypeScript from Java to keep the frontend in sync with the backend model without manual duplication.

Running `./gradlew clean installDist` triggers `typescript-generator-core` (v3.2.1263) as part of the `model-util` build step. It inspects the compiled `model` module and emits:

- TypeScript interfaces to `ui/component/model/`: one interface per Java asset or value type.
- REST API client stubs to `ui/component/rest/`: typed wrappers around the OpenRemote REST endpoints.

Both the Lit Web Components app (`ui/app/custom/`) and the React app (`ui/app/custom-react/`) declare these as workspace dependencies, so they receive the generated types via Yarn workspaces without any copying.

= Build and Deployment

== Build Workflow

#snippet(
  caption: [Full build producing deployment-ready artefacts.]
)[
  ```bash
  # 1. Compile, generate TypeScript, build UI, prepare deployment artefacts
  ./gradlew clean installDist

  # 2. Build the custom deployment container image
  DEPLOYMENT_VERSION=$(git rev-parse --short HEAD)
  docker build -t pankalog/fleet-deployment:$DEPLOYMENT_VERSION ./deployment/build/

  # 3. Bring up the full stack
  OR_ADMIN_PASSWORD=secret \
  OR_HOSTNAME=fleet.example.com \
  DEPLOYMENT_VERSION=$DEPLOYMENT_VERSION \
  docker-compose up -d
  ```
] <build-workflow>

Step 1 is the only step that touches Java and TypeScript. Everything downstream is just packaging and orchestration.

== Service Startup Sequence

Docker Compose enforces a health-check-based startup order:

+ `deployment` container runs to completion, populating the `deployment-data` volume with extension JARs, UI files, provisioning JSON, and device parameter definitions.
+ `postgresql` initialises the database schema and becomes healthy.
+ `keycloak` connects to PostgreSQL, configures the OpenRemote realm, and becomes healthy.
+ `manager` starts, loads extension JARs from `/deployment/manager/extensions/`, registers `TeltonikaMQTTHandler`, and becomes healthy.
+ `proxy` (HAProxy) starts last and begins accepting external HTTPS and MQTTS traffic.

== CI/CD

Two GitHub Actions workflows handle automation:

- `ci_cd.yml`: delegates to the OpenRemote main repository CI pipeline for standard build and test validation on every push.
- `publish-release.yml`: triggers on pushes to `main` that carry a `V`-prefixed Git tag (managed by Axion Release). It uses Docker Buildx to build and push multi-platform (`linux/amd64` and `linux/arm64`) images to Docker Hub under the `pankalog` organisation.

Axion Release derives the version from the nearest reachable Git tag, so no manual version bumping is needed. Create a tag with `git tag V1.2.3` and push it; the release workflow handles the rest.

= Developer Onboarding

== Prerequisites

- Java 21 JDK
- Gradle 9.1 (or use the `gradlew` wrapper)
- Node.js 20+ and Yarn 4.12.0
- Docker and Docker Compose with Buildx
- PlantUML (for regenerating architecture diagrams)

== First-time Setup

#snippet(
  caption: [Clone, build, and start the stack locally.]
)[
  ```bash
  git clone https://github.com/pankalog/fleet-management
  cd fleet-management

  # Full build (compiles Java, generates TS, builds UI)
  ./gradlew clean installDist

  # Start the stack in development mode
  OR_ADMIN_PASSWORD=secret OR_HOSTNAME=localhost OR_DEV_MODE=true \
  docker-compose up -d
  ```
] <first-time-setup>

The manager UI is available at `https://localhost` once the stack is healthy. Default credentials are `admin` / `<OR_ADMIN_PASSWORD>`.

== Adding a New Device Model

+ Obtain the parameter JSON for the device from Teltonika's documentation (same format as `deployment/manager/fleet/FMC003.json`).
+ Place the JSON file in `deployment/manager/fleet/`.
+ In the running manager, create a `TeltonikaModelConfigurationAsset`, set its `modelNumber` attribute to the model identifier, and load the parameter JSON into `TeltonikaParameterData`.
+ Set the `defaultModelNumber` on the `TeltonikaConfigurationAsset` if this should be the fallback model.

No code changes are required for a new device model.

== Adding New Vehicle Attributes

+ Add an `AttributeDescriptor` to `CarAsset` (or create a new `VehicleAsset` subclass).
+ If the attribute maps to a Teltonika AVL I/O element, use `TeltonikaModelConfigurationAsset.getPayloadAttributeMeta(...)` in the descriptor to register the mapping.
+ Rebuild with `./gradlew clean installDist`: the TypeScript interfaces regenerate automatically.
+ Rebuild the deployment image and redeploy.

== Running Tests

#snippet(
  caption: [Run the integration test suite.]
)[
  ```bash
  ./gradlew test
  # or with the test compose file for a full stack integration run
  docker-compose -f docker-compose-test.yml up --abort-on-container-exit
  ```
] <run-tests>

#appendix[
= Configuration Reference

== TeltonikaConfigurationAsset Defaults

When provisioning a new deployment, create a `TeltonikaConfigurationAsset` with at minimum:

```
Enabled            = true
CheckForValidIMEI  = true
StorePayloads      = true
defaultModelNumber = FMC003
```

Leave `deviceIMEIWhitelist` empty to allow all devices.

== docker-compose Environment Variables

Full list of supported variables beyond the required ones:

#table(
  columns: (auto, auto, 1fr),
  stroke: 0.5pt,
  [*Variable*], [*Default*], [*Description*],
  [`PROXY_VERSION`], [`latest`], [HAProxy image tag],
  [`POSTGRESQL_VERSION`], [`latest`], [PostgreSQL image tag],
  [`KEYCLOAK_VERSION`], [`latest`], [Keycloak image tag],
  [`OR_ADDITIONAL_HOSTNAMES`], [empty], [Extra hostnames for TLS certificate SANs],
  [`OR_SETUP_TYPE`], [empty], [Setup profile (`staging`, `production`)],
  [`OR_SETUP_RUN_ON_RESTART`], [empty], [Force setup re-run on manager restart],
  [`OR_EMAIL_HOST`], [empty], [SMTP server hostname],
  [`OR_EMAIL_USER`], [empty], [SMTP authentication username],
  [`OR_EMAIL_PASSWORD`], [empty], [SMTP authentication password],
  [`OR_EMAIL_FROM`], [empty], [From address for system emails],
  [`OR_EMAIL_ADMIN`], [empty], [Let's Encrypt registration email (also `LE_EMAIL`)],
)

= Glossary

#table(
  columns: (auto, 1fr),
  stroke: 0.5pt,
  [*Term*], [*Definition*],
  [AVL], [Automatic Vehicle Location: the data protocol used by Teltonika devices to transmit GPS and I/O element data],
  [I/O Element], [A named, typed data point in a Teltonika AVL payload, identified by an integer property ID],
  [IMEI], [International Mobile Equipment Identity: a 15-digit identifier unique to each Teltonika device, used as the stable device key],
  [OpenRemote], [Open-source IoT platform providing the asset model, rule engine, MQTT broker, REST API, and frontend framework that this project extends],
  [Realm], [An OpenRemote multi-tenancy unit; each realm has its own users, assets, and MQTT namespace],
  [AVL ID 239/240], [Teltonika standard I/O element IDs for ignition status and movement detection respectively],
  [Axion Release], [Gradle plugin that derives semantic version numbers from Git tags, used here to drive the Docker image tagging pipeline],
)
]
