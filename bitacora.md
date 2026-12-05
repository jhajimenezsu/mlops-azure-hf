# Bitácora del taller MLOps en Azure + Hugging Face

Guía seguida: README del repo plantilla `RafaelCampoTech/mlops-azure-hf`.
Copia de trabajo: `jhajimenezsu/mlops-azure-hf` (formato de objetos **SHA-256**).
Fecha: 2026-12-05.

> Esta bitácora no contiene secretos. Los IDs de suscripción, tenant y
> aplicación se omiten; viven en `terraform.tfvars` (ignorado por git) y en los
> secretos de GitHub Actions.

---

## Resumen

| Paso de la guía | Estado |
|---|---|
| Preparación del entorno local | ✅ |
| Paso 1: infraestructura con Terraform | ✅ (13 recursos) |
| Paso 2: secretos de GitHub Actions | ✅ |
| Paso 3: registrar dos modelos | ✅ (versiones 1 y 2) |
| Paso 4: evaluar y comparar | ⏳ en curso |
| Matriz, DECISION.md, análisis de la matriz de confusión | pendiente |
| Limpieza (`just destroy-all`) | pendiente |

Cambios propios subidos a `main` (además del commit inicial de la plantilla):

| Commit | Cambio |
|---|---|
| `09d300b` | Infra adaptada a mis cuentas y `terraform destroy` totalmente limpio |
| `7f6e30a` | La app de Entra ID y su Service Principal se crean con dueño |
| `32a86aa` | Checkout compatible con repos SHA-256 en los workflows |
| `b21f0ff` | Soporte del *subject* OIDC inmutable de GitHub |

---

## 1. Preparación del entorno local

Herramientas encontradas e instaladas en Windows 11:

| Herramienta | Resultado |
|---|---|
| Azure CLI | ya instalada (2.90.0) |
| Git, curl | ya instalados |
| Python | 3.14 (la guía pide 3.11; no afecta porque la evaluación corre en Azure ML) |
| Terraform | instalado con `winget install Hashicorp.Terraform` (1.17.2) |
| Extensión `az ml` | instalada (2.45.2) |
| just | instalado con `./install-just.sh` de la guía (usa `winget install Casey.Just`, 1.59.0) |
| GitHub CLI | instalado con winget (al final no se pudo usar, ver errores) |

`just install` ejecutó `terraform init` y descargó los providers `azurerm` 4.81.0
y `azuread` 3.10.0.

**Errores y cómo se resolvieron**

- **Conexión intermitente a github.com y aka.ms.** El primer `git clone` y la
  primera instalación de la extensión `ml` fallaron por *timeout*. Se resolvió
  reintentando. El problema se repitió en varios `git push` y en la API de
  GitHub, así que los comandos posteriores se ejecutaron con reintentos.
- **`terraform` y `just` no se reconocían** después de instalarlos: winget
  modifica el PATH solo para terminales nuevas. Hay que reabrir la terminal (en
  esta sesión se usaron con su ruta completa).

## 2. Elección de cuenta y suscripción de Azure

- La sesión de `az` estaba iniciada con una cuenta corporativa cuya única
  suscripción accesible era **de producción**. Se descartó: el taller crea una
  app de Entra ID, credenciales OIDC y roles RBAC que dejan a un repo público
  desplegar en la suscripción. Las otras dos suscripciones visibles no daban
  permisos de lectura.
- Además, la red corporativa **inspecciona TLS**: `graph.microsoft.com`
  respondió con *self-signed certificate in certificate chain*, lo que habría
  roto el módulo de Entra ID.
- **Decisión:** crear una cuenta gratuita de Azure aparte. `az login` con la
  cuenta universitaria; quedó como suscripción activa, rol **Owner**, y el
  tenant permite registrar aplicaciones (`allowedToCreateApps = true`).

## 3. Paso 1: infraestructura con Terraform

### Adecuación del repo a mis cuentas

Se revisaron todas las variables y archivos buscando datos del autor original:

- Casi todo estaba parametrizado vía `terraform.tfvars` y secretos de GitHub.
- **Único dato duro del autor:** su subscription ID en `scripts/5_job.sh`. Se
  reemplazó por `az account show --query id`.
- Se creó `infra/workshop/terraform.tfvars` (ignorado por git) con:
  `project = "mlops-taller"` (como pide la guía), mi correo para alertas,
  `github_owner = "jhajimenezsu"`, `github_repo = "mlops-azure-hf"` y el sufijo
  `jhjc04` para Storage y Key Vault.
- Se verificó que los nombres globales estuvieran libres:
  `stmlopstallerjhjc04` (≤ 24 caracteres) y `kv-mlops-taller-jhjc04`.

### Terraform como orquestador único

Objetivo: que un solo `terraform destroy` deje la suscripción limpia. Se
encontró lo siguiente fuera de Terraform y se corrigió en `providers.tf`:

| Problema | Solución |
|---|---|
| Proveedores de recursos registrados a mano con `az provider register` | `resource_providers_to_register` en el provider |
| `azurerm` 4.x exige `subscription_id` | Variable `subscription_id` en `variables.tf` / tfvars |
| El workspace de ML queda 14 días en *soft-delete* al destruir y bloquea el nombre | `purge_soft_deleted_workspace_on_destroy = true` |

El Key Vault ya tenía `purge_soft_delete_on_destroy = true` y
`purge_protection_enabled = false`. El Container Registry que Azure ML crea al
construir entornos queda dentro del resource group y se borra con él.

**Errores**

- `az storage account check-name` devolvió **SubscriptionNotFound**: en una
  suscripción nueva los proveedores (`Microsoft.Storage`, etc.) no están
  registrados. Se registraron y luego se movió el registro a Terraform.
- `az vm list-usage` no devolvía nada hasta registrar `Microsoft.Compute`.
  Cuota verificada: 4 vCPU de la familia DSv2; el clúster usa 1 nodo de 2 vCPU.
- `terraform.tfvars` no incluía `subscription_id` y `azurerm` 4.x lo exige; se
  usó temporalmente `ARM_SUBSCRIPTION_ID` y luego se pasó a variable.

### `just apply-all`

Se crearon sin problema: resource group, presupuesto (USD 20/mes, alertas al
50/80/100 %), Storage, Key Vault y su rol, Log Analytics, Application Insights,
workspace de ML y clúster `cpu-taller` (`Standard_DS2_v2`, 0–1 nodos).

**Error: 403 al crear el Service Principal y la credencial federada**

```
Authorization_RequestDenied: Insufficient privileges to complete the
operation. Request principal is not the owner.
```

- Causa: el módulo `6_github` creaba la app de Entra ID **sin dueños**. En un
  tenant donde los usuarios pueden registrar apps pero no son administradores,
  una app sin dueño no admite Service Principal ni credenciales, y tampoco se
  puede modificar ni borrar.
- Solución: `owners = [data.azuread_client_config.current.object_id]` en la
  app y en el Service Principal.
- La app huérfana del primer intento no se pudo modificar ni borrar (403). Se
  quitó del estado (`terraform state rm`) y Terraform creó una nueva con dueño.
  **Pendiente:** pedir a un administrador del tenant que elimine la app huérfana
  `gh-mlops-jhajimenezsu` sin dueño (no tiene credenciales, SP ni permisos).

Resultado final: 13 recursos, `terraform plan` sin cambios pendientes.

### Recursos creados

| Recurso | Nombre |
|---|---|
| Resource group | `rg-mlops-taller` |
| Presupuesto | `budget-mlops-taller` |
| Storage | `stmlopstallerjhjc04` |
| Key Vault | `kv-mlops-taller-jhjc04` |
| Log Analytics | `log-mlops-taller` |
| Application Insights | `appi-mlops-taller` |
| Workspace de ML | `mlw-mlops-taller` |
| Clúster | `cpu-taller` |
| App de Entra ID + SP | `gh-mlops-jhajimenezsu` |
| Credencial federada | `github-main` |
| Roles | Contributor (SP sobre el RG), Key Vault Administrator (mi usuario sobre el KV) |

## 4. Paso 2: secretos de GitHub Actions

Se intentó crearlos con `gh secret set`, pero `gh auth login` falló dos veces
por la conexión intermitente a github.com. Se crearon a mano en
*Settings → Secrets and variables → Actions*: `AZURE_CLIENT_ID`,
`AZURE_TENANT_ID` y `AZURE_SUBSCRIPTION_ID` (valores de `terraform output`).

## 5. Paso 3: registrar modelos

La tabla del README no traía los hashes de revisión. Se obtuvieron de la API de
Hugging Face (commit actual de `main`) y se verificó que cada `config.json`
tuviera exactamente las etiquetas `negative`, `neutral`, `positive`, que es lo
que valida `scripts/register_model.py`.

| Modelo | Revisión |
|---|---|
| `lxyuan/distilbert-base-multilingual-cased-sentiments-student` | `cf991100d706c13c0a080c097134c05b7f436c45` |
| `cardiffnlp/twitter-xlm-roberta-base-sentiment` | `f2f1202b1bdeb07342385c3f807f9c07cd8f5cf8` |
| `cardiffnlp/twitter-roberta-base-sentiment-latest` (control, no usado aún) | `3216a57f2a0d9c45a2e6c20157c20c49fb4bf9c7` |

> Si el instructor publica revisiones distintas, usar las suyas para comparar
> con el resto de la clase.

### Error 1: `actions/checkout@v4` y repos SHA-256

```
couldn't find remote ref 7f6e30a425f9f21c33b7033e647aeaedaa7a6054b09ff6b551736963d1925e0b
```

- Causa: el repo se creó con formato de objetos **SHA-256** (hash de 64
  caracteres) y `actions/checkout@v4` inicializa un repo SHA-1.
- Solución (en ambos workflows): un paso `Checkout` con `git` que elige el
  formato según la longitud de `GITHUB_SHA`, hace `fetch --depth 1` del commit
  exacto con el token de la corrida y lo deja en `FETCH_HEAD`. Se probó en
  local antes de subirlo.

### Error 2: *subject* OIDC inmutable

```
AADSTS700213: No matching federated identity record found for presented
assertion subject 'repo:jhajimenezsu@111210020/mlops-azure-hf@1484989827:ref:refs/heads/main'
```

- Causa: GitHub presenta el *subject* en el formato nuevo con IDs numéricos
  inmutables (`owner@id/repo@id`); la credencial esperaba el clásico
  `repo:jhajimenezsu/mlops-azure-hf:ref:refs/heads/main`.
- Solución: variables opcionales `github_owner_id` y `github_repo_id`. Si están
  definidas, el módulo usa el formato inmutable; si no, el clásico. IDs
  verificados con la API de GitHub. Se aplicó con Terraform (1 cambio en sitio)
  para que el destroy siga cubriendo la credencial.

### Resultado

| Corrida | Versión | Modelo | Resultado |
|---|---|---|---|
| `47564122561` | 1 (baseline) | distilbert multilingüe | ✅ registrado |
| `47564455172` | 2 (candidato) | xlm-roberta | ✅ registrado |

Ambas quedaron en `sentimiento-grupo-1` con `repo_id` y `revision` en los tags.

## 6. Paso 4: evaluación

Parámetros de `eval-model`: `model_name = sentimiento-grupo-1`,
`candidate_version = 2`, `baseline_version = 1`.

Puerta (`evals/evals.yml`): F1 macro ≥ 0.70; recall ≥ 0.50 por clase; caída
por subgrupo ≤ 0.05 frente al baseline; latencia p95 ≤ 300 ms.

Nota: el conjunto visible `data/eval/eval.csv` tiene solo unas 7 filas, así que
las métricas serán ruidosas.

### Error: `az ml job create --stream` falla con base64

La corrida `47564799437` de `eval-model` falló en *Submit evaluation* 11 s
después de enviar el job, pero **el job de Azure ML siguió corriendo** (estado
*Preparing* mientras se construía la imagen del entorno). Reproducido en local:

```
ERROR: Met error <class 'binascii.Error'>: Incorrect padding
  ... _artifact_utilities.py, list_logs_in_datastore
  ... azure/storage/blob/_shared_access_signature.py, generate_blob_sas
```

- Causa: al hacer *stream* de logs, la extensión `az ml` (2.45.2) intenta
  firmar un SAS con la llave del datastore y la llave que obtiene no es base64
  válido. No es la evaluación ni la configuración de OIDC; el storage tiene la
  llave compartida habilitada.
- Solución: en `eval-model.yml`, el paso *Submit evaluation* ya no usa
  `--stream`. Envía el job, muestra el enlace a Studio y consulta el estado
  cada 30 s; sale con 0 si queda *Completed* y con 1 (imprimiendo el error) si
  queda *Failed*, *Canceled* o *NotResponding*. Se mantiene la regla de la
  guía: job fallido = puerta no superada.

*(Resultados pendientes.)*

---

## Lecciones

1. Hacer talleres en una suscripción aislada, nunca en la de producción.
2. En tenants sin rol de administrador, declarar siempre `owners` en las apps de
   Entra ID creadas por Terraform; una app huérfana no se puede arreglar sin un
   administrador.
3. Los repos SHA-256 todavía no son compatibles con todas las actions;
   `actions/checkout@v4` no lo es.
4. GitHub ya emite *subjects* OIDC con IDs inmutables; la credencial federada
   debe coincidir carácter por carácter.
5. Para que `terraform destroy` deje todo limpio, revisar *soft-delete* (Key
   Vault, workspace de ML) y todo lo que se haga a mano con `az`.
