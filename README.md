# ☸️ Kubernetes **Deployment** Terraform Module

> Provisions a single `kubernetes_deployment_v1` keystone plus its Pod template's containers, init
> containers, and volumes as keyed `for_each` collections. Targets `hashicorp/kubernetes ~> 3.2`.

## Badge row

![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12.0-7B42BC)
![Provider](https://img.shields.io/badge/kubernetes-~%3E3.2-326CE5)
![Module Version](https://img.shields.io/badge/module-v1.0.0-1F6FEB)
![Module Type](https://img.shields.io/badge/type-composite-8957E5)
![Resources](https://img.shields.io/badge/resources-1_keystone-2E7D32)
![Posture](https://img.shields.io/badge/posture-plan--only-1A2C4E)

## 🧩 Overview

- Manages exactly one `kubernetes_deployment_v1` keystone resource named `this`.
- Renders the Pod template's `containers`, `init_containers`, and `volumes` as keyed `for_each` map
 collections — never `count` — matching the Kubernetes API's own name-uniqueness constraint on each.
- Every container carries a **required** `resources.requests`/`resources.limits` block (`cpu` and
 `memory` both mandatory in each) — unbounded workloads are a hard requirement in this library, not
 a caller toggle.
- Every container defaults to the secure trio: `run_as_non_root = true`,
 `allow_privilege_escalation = false`, `read_only_root_filesystem = true`, `privileged = false`,
 `capabilities.drop = ["ALL"]`.
- `spec.selector.match_labels` is always a strict subset of the Pod template's own labels by
 construction — the module derives both from one `selector_labels` input, so it is structurally
 impossible to author a Deployment whose selector doesn't match its own Pods.
- `host_network`/`host_pid`/`host_ipc` are pinned `false` and are **not exposed as variables** at
 all — a caller needing host namespaces uses a separate, explicitly-named privileged module.
- `automount_service_account_token` defaults `false` and is rendered explicitly (see "✅ Provider /
 Versions" — this module discovered and works around a real provider quirk here).
- Volume sources modeled: `config_map`, `secret`, `empty_dir`, `persistent_volume_claim`, `host_path`
 — the five confirmed present in the live schema this module targets for v1.

> 💡 **Why it matters:** the Deployment is the highest-traffic resource in this catalog, and its
> Pod-template shape (containers/init_containers/volumes as `for_each` maps keyed by name) is the
> pattern `terraform-kubernetes-stateful-set`, `-daemon-set`, `-job`, and `-cron-job` all reuse verbatim.
> Getting the map-key choice right here — container/volume name, but `mount_path`/`device_path` one
> level deeper for mounts — means every later workload module inherits a pattern that never produces
> a spurious destroy/recreate diff when a container or volume is added, removed, or reordered.

---

## ❤️ Support this project

If these Terraform modules have been helpful to you or your organization, I'd appreciate your support in any of the following ways:

- ⭐ **Star this repository** to help others discover this Terraform module.
- 🤝 **Connect with me on LinkedIn:** [linkedin.com/in/microsoftexpert](https://www.linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

Whether it's a star, a professional connection, or a coffee, every gesture helps keep these modules actively maintained and continually improving. Thank you for being part of the community!

---

## 🗺️ Where this fits

```mermaid
graph LR
 NS["terraform-kubernetes-namespace"]:::sibling
 SA["terraform-kubernetes-service-account"]:::sibling
 CM["terraform-kubernetes-config-map"]:::sibling
 SEC["terraform-kubernetes-secret"]:::sibling
 PVC["terraform-kubernetes-persistent-volume-claim"]:::sibling
 PC["terraform-kubernetes-priority-class"]:::sibling
 DEP["terraform-kubernetes-deployment"]:::thismodule
 SVC["terraform-kubernetes-service"]:::sibling
 HPA["terraform-kubernetes-horizontal-pod-autoscaler"]:::sibling
 PDB["terraform-kubernetes-pod-disruption-budget"]:::sibling

 NS -- "name -> metadata.namespace" --> DEP
 SA -- "name -> service_account_name" --> DEP
 CM -- "name -> env_from / volumes.config_map.name" --> DEP
 SEC -- "name -> env.value_from.secret_key_ref.name / volumes.secret.secret_name" --> DEP
 PVC -- "name -> volumes.persistent_volume_claim.claim_name" --> DEP
 PC -- "name -> priority_class_name" --> DEP
 DEP -- "name, pod_template_labels -> selector" --> SVC
 DEP -- "name -> scale_target_ref" --> HPA
 DEP -- "name, pod_template_labels -> selector" --> PDB

 classDef thismodule fill:#326CE5,color:#ffffff,stroke:#1A2C4E,stroke-width:2px
 classDef sibling fill:#E8EAED,color:#1A2C4E,stroke:#8895A7,stroke-width:1px
```

*(Validated via the Mermaid Chart MCP before embedding.)*

## 🧬 What this builds

```mermaid
graph TD
 DEP["kubernetes_deployment_v1.this"]:::keystone
 SEL["spec.selector.match_labels
var.selector_labels"]:::attr
 STRAT["spec.strategy
var.strategy"]:::attr
 TMPL["spec.template
Pod template"]:::attr
 CONT["container
for_each var.containers
keyed by container name"]:::child
 INIT["init_container
for_each var.init_containers
keyed by container name"]:::child
 VOL["volume
for_each var.volumes
keyed by volume name"]:::child
 ENV["env
for_each keyed by env name"]:::grandchild
 ENVFROM["env_from
ordered list"]:::grandchild
 PORT["port
for_each keyed by logical port name"]:::grandchild
 VM["volume_mount
for_each keyed by mount_path"]:::grandchild
 PROBE["liveness / readiness / startup probes"]:::grandchild
 CMVOL["config_map / secret / empty_dir /
persistent_volume_claim / host_path"]:::grandchild

 DEP --> SEL
 DEP --> STRAT
 DEP --> TMPL
 TMPL --> CONT
 TMPL --> INIT
 TMPL --> VOL
 CONT --> ENV
 CONT --> ENVFROM
 CONT --> PORT
 CONT --> VM
 CONT --> PROBE
 VOL --> CMVOL

 classDef keystone fill:#1A2C4E,color:#ffffff,stroke:#326CE5,stroke-width:2px
 classDef attr fill:#E8EAED,color:#1A2C4E,stroke:#8895A7,stroke-width:1px
 classDef child fill:#326CE5,color:#ffffff,stroke:#1A2C4E,stroke-width:2px
 classDef grandchild fill:#E8EAED,color:#1A2C4E,stroke:#8895A7,stroke-width:1px,stroke-dasharray: 3 3
```

*(Validated via the Mermaid Chart MCP before embedding.)*

**Resource inventory:** one keystone (`kubernetes_deployment_v1.this`), rendered from 37 input
variables. Zero, one, or many `container`/`init_container`/`volume` blocks per `apply`, driven
entirely by the size of `var.containers` / `var.init_containers` / `var.volumes`.

## ✅ Provider / Versions

| | |
|---|---|
| Terraform floor | `>= 1.12.0` |
| Provider | `hashicorp/kubernetes ~> 3.2` (pinned `3.2.1` at authoring time) |
| Provider block | None — the caller configures cluster auth (see this suite's Authentication model convention) |

**Schema notes that bite** (verified against the live provider schema /
`terraform providers schema -json`, not assumed from a sibling provider):

- **`spec.selector` is immutable after creation.** The live schema does not mark it `ForceNew`, so
 `terraform plan` will not flag a selector change — it plans clean and fails only at `apply` with a
 `field is immutable` error from the API server. See Troubleshooting.
- **`spec.replicas` is typed `String`, not `Number`, in the live schema** ("to be able to
 distinguish between explicit zero and not specified"). This module accepts `replicas` as `number`
 for caller ergonomics and renders `tostring(var.replicas)`.
- **`spec.template.spec.automount_service_account_token` defaults to `true` at plan/apply time when
 left unset — even though the live schema shows this attribute as plain `Optional`, with no
 `Computed` flag and no `Default` key.** This was discovered by this module's own `terraform plan`
 sanity check during authoring, not assumed: with the field entirely absent from `main.tf`,
 `terraform plan` rendered `automount_service_account_token = true` on a brand-new Pod template.
 That is a `hashicorp/kubernetes` provider-internal behavior, not a Terraform-core or
 schema-declared default — and it silently overrides whatever
 `terraform-kubernetes-service-account`'s own automount setting resolved to for the referenced
 ServiceAccount, because an explicit Pod-level value (even one the provider injected rather than
 the caller typing it) wins over the ServiceAccount's default at admission time. This module now
 sets the field explicitly via the `automount_service_account_token` variable (default `false`)
 rather than leaving it unset.
- **`spec.template.spec.restart_policy` only accepts `"Always"` for a Deployment.** Present in the
 schema, but the Kubernetes API rejects any other value on a Deployment's Pod template — this
 module hardcodes it rather than exposing a variable with exactly one non-failing value.
- **Container-level `restart_policy`, when set, must be `"Always"`.** This is the native-sidecar
 feature (Kubernetes 1.28+) — any other value is rejected. Leave it `null` for a normal container.
- **`resources.requests`/`resources.limits` are flat `map(string)` attributes, not nested blocks**,
 on both `container` and `init_container` — this module assembles them from typed `cpu`/`memory`/
 `ephemeral_storage` fields and drops any unset key rather than sending an explicit `null`.
- **`kubernetes_deployment_v1` is one of the handful of resources in this provider that defines its
 own `timeouts` block** (`create`/`update`/`delete`, all undocumented-default strings) — modeled
 here per this suite's convention, not assumed universally.
- **`wait_for_rollout` (default `true`) can make `apply` appear to hang** if the new Pod template can
 never become Ready (bad image tag, failing readiness probe, insufficient quota) — see
 Troubleshooting.

## 🔑 Required RBAC Permissions

Namespaced Role granting `get`, `list`, `watch`, `create`, `update`, `patch`, `delete` on
`deployments` in the `apps` API group, scoped to the target namespace. No cluster-scoped permissions
required.

## Kubernetes Prerequisites

Target namespace must exist. Any ConfigMap/Secret/PersistentVolumeClaim/PriorityClass referenced by
name must exist before `apply` — `plan` does not validate cross-object references against live
cluster state, so a typo'd reference name plans clean and fails only at `apply`. A ServiceAccount
referenced by `service_account_name` must exist before `apply` for the same reason.

## 📁 Module Structure

```
terraform-kubernetes-deployment/
├── providers.tf # terraform + required_providers block, no provider "kubernetes" {}
├── variables.tf # 37 typed input variables
├── main.tf # kubernetes_deployment_v1.this + all dynamic blocks
├── outputs.tf # 9 outputs, id first (primary_output)
├── README.md # this file
├── SCOPE.md # design intent, consumes/emits, RBAC, prerequisites, provider gotchas
└── examples/
```

## ⚙️ Quick Start

```hcl
# Caller configures the kubernetes provider (including exec auth) before invoking this module —
# never inside the module itself, per this suite's Authentication model convention.

module "app" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "reporting-api"
    namespace = "reporting"
  }

  selector_labels = {
    "app.kubernetes.io/name" = "reporting-api"
  }

  containers = {
    app = {
      image = "internal-registry.example.com/reporting-api:1.4.2"

      resources = {
        requests = { cpu = "100m", memory = "128Mi" }
        limits   = { cpu = "500m", memory = "512Mi" }
      }

      ports = {
        http = { container_port = 8080 }
      }
    }
  }
}
```

## 🔌 Cross-Module Contract

**Consumes**

| Input | Type | Source module |
|---|---|---|
| `metadata.namespace` | `string` | `terraform-kubernetes-namespace` (`name` output) |
| `service_account_name` | `optional(string)` | `terraform-kubernetes-service-account` (`name` output) |
| `containers[*].env[*].value_from.secret_key_ref.name` | `string` | `terraform-kubernetes-secret` (`name` output) |
| `containers[*].env_from[*].config_map_ref.name` | `string` | `terraform-kubernetes-config-map` (`name` output) |
| `volumes[*].secret.secret_name` | `string` | `terraform-kubernetes-secret` (`name` output) |
| `volumes[*].config_map.name` | `string` | `terraform-kubernetes-config-map` (`name` output) |
| `volumes[*].persistent_volume_claim.claim_name` | `string` | `terraform-kubernetes-persistent-volume-claim` (`name` output) |
| `priority_class_name` | `optional(string)` | `terraform-kubernetes-priority-class` (`name` output) |

**Emits**

| Output | Description | Consumed by |
|---|---|---|
| `id` | Terraform resource id — **primary_output** | any module cross-referencing this Deployment |
| `uid` | Kubernetes API server UID, survives Terraform-side replace | audit/observability tooling |
| `name` | `metadata.name` | `terraform-kubernetes-service` (target), `terraform-kubernetes-horizontal-pod-autoscaler` (`scale_target_ref.name`) |
| `namespace` | `metadata.namespace` | `terraform-kubernetes-service`, `terraform-kubernetes-horizontal-pod-autoscaler` |
| `pod_template_labels` | `merge(selector_labels, pod_template_labels)` | `terraform-kubernetes-service` (selector input) |
| `selector_labels` | rendered `spec.selector.match_labels` | audit/verification |
| `labels` | Deployment object's own `metadata.labels` | audit/observability |
| `annotations` | Deployment object's own `metadata.annotations` | audit/observability |
| `replicas` | rendered `spec.replicas` (string) | audit/observability; drifts under an active HPA |

## 📚 Example Library

<details><summary><strong>1 · Minimal single-container Deployment</strong></summary>

The smallest valid call. `resources.requests`/`resources.limits` are required even here.

```hcl
module "minimal" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "hello-world"
    namespace = "sandbox"
  }

  selector_labels = {
    "app.kubernetes.io/name" = "hello-world"
  }

  containers = {
    app = {
      image = "nginx:1.27"
      resources = {
        requests = { cpu = "50m", memory = "64Mi" }
        limits   = { cpu = "100m", memory = "128Mi" }
      }
    }
  }
}
```

> 💡 The rendered Pod template's labels always include every key in `selector_labels` — there is no
> way to author a selector/template mismatch through this module.
</details>

<details><summary><strong>2 · Multi-container Deployment at scale (3 containers, 2 volumes)</strong></summary>

Showcases the `for_each`-at-scale pattern this module establishes for sibling composites — a sidecar
pattern with a log shipper and a metrics exporter alongside the main app container.

```hcl
module "app_with_sidecars" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "orders-api"
    namespace = "orders"
  }

  selector_labels = {
    "app.kubernetes.io/name" = "orders-api"
  }

  volumes = {
    shared-logs = {
      empty_dir = {}
    }
    tls-certs = {
      secret = {
        secret_name = "orders-api-tls"
      }
    }
  }

  containers = {
    app = {
      image = "internal-registry.example.com/orders-api:2.3.0"
      resources = {
        requests = { cpu = "250m", memory = "256Mi" }
        limits   = { cpu = "1", memory = "1Gi" }
      }
      ports = {
        http = { container_port = 8080 }
      }
      volume_mounts = {
        "/var/log/app" = { name = "shared-logs" }
        "/etc/tls"     = { name = "tls-certs", read_only = true }
      }
    }

    log-shipper = {
      image = "internal-registry.example.com/fluent-bit:2.1.0"
      resources = {
        requests = { cpu = "50m", memory = "64Mi" }
        limits   = { cpu = "100m", memory = "128Mi" }
      }
      volume_mounts = {
        "/var/log/app" = { name = "shared-logs", read_only = true }
      }
    }

    metrics-exporter = {
      image = "internal-registry.example.com/prometheus-exporter:1.0.0"
      resources = {
        requests = { cpu = "25m", memory = "32Mi" }
        limits   = { cpu = "50m", memory = "64Mi" }
      }
      ports = {
        metrics = { container_port = 9090 }
      }
    }
  }
}
```

> 💡 `volume_mounts` is keyed by `mount_path`, not by volume name — `shared-logs` is legally mounted
> twice here (once per container) at two different, independently-keyed paths.
</details>

<details><summary><strong>3 · Init container performing a migration before the app starts</strong></summary>

```hcl
module "app_with_init_container" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "billing-worker"
    namespace = "billing"
  }

  selector_labels = {
    "app.kubernetes.io/name" = "billing-worker"
  }

  init_containers = {
    run-migrations = {
      image   = "internal-registry.example.com/billing-migrate:4.1.0"
      command = ["./migrate", "up"]
      resources = {
        requests = { cpu = "100m", memory = "128Mi" }
        limits   = { cpu = "250m", memory = "256Mi" }
      }
    }
  }

  containers = {
    worker = {
      image = "internal-registry.example.com/billing-worker:4.1.0"
      resources = {
        requests = { cpu = "200m", memory = "256Mi" }
        limits   = { cpu = "500m", memory = "512Mi" }
      }
    }
  }
}
```

> ℹ️ Init containers run to completion in map order before any regular container starts, unless a
> given entry sets `restart_policy = "Always"` (the native-sidecar feature) — see variables.tf.
</details>

<details><summary><strong>4 · Liveness, readiness, and startup probes</strong></summary>

```hcl
module "app_with_probes" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "payments-gateway"
    namespace = "payments-platform"
  }

  selector_labels = {
    "app.kubernetes.io/name" = "payments-gateway"
  }

  containers = {
    app = {
      image = "internal-registry.example.com/payments-gateway:3.0.1"
      resources = {
        requests = { cpu = "500m", memory = "512Mi" }
        limits   = { cpu = "1", memory = "1Gi" }
      }
      ports = {
        http = { container_port = 8443 }
      }
      startup_probe = {
        http_get          = { path = "/healthz/startup", port = "8443", scheme = "HTTPS" }
        failure_threshold = 30
        period_seconds    = 5
      }
      readiness_probe = {
        http_get = { path = "/healthz/ready", port = "8443", scheme = "HTTPS" }
      }
      liveness_probe = {
        http_get       = { path = "/healthz/live", port = "8443", scheme = "HTTPS" }
        period_seconds = 15
      }
    }
  }
}
```

> ⚠️ This is a payments-adjacent workload — treat readiness/liveness probe paths as part of the
> service's change-controlled contract, not incidental config.
</details>

<details><summary><strong>5 · Environment variables from a ConfigMap and a Secret</strong></summary>

```hcl
module "app_with_env" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "notifications-service"
    namespace = "notifications"
  }

  selector_labels = {
    "app.kubernetes.io/name" = "notifications-service"
  }

  containers = {
    app = {
      image = "internal-registry.example.com/notifications-service:1.2.0"
      resources = {
        requests = { cpu = "100m", memory = "128Mi" }
        limits   = { cpu = "250m", memory = "256Mi" }
      }

      env_from = [
        { config_map_ref = { name = "notifications-config" } },
      ]

      env = {
        SMTP_PASSWORD = {
          value_from = {
            secret_key_ref = {
              name = "notifications-smtp-secret"
              key  = "password"
            }
          }
        }
        LOG_LEVEL = {
          value = "info"
        }
      }
    }
  }
}
```

> 💡 `notifications-config` and `notifications-smtp-secret` are names only — this module never
> creates either. See Example 15 for the full end-to-end composition wiring real sibling outputs in.
</details>

<details><summary><strong>6 · ConfigMap and Secret volumes</strong></summary>

```hcl
module "app_with_config_volumes" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "reporting-worker"
    namespace = "reporting"
  }

  selector_labels = {
    "app.kubernetes.io/name" = "reporting-worker"
  }

  volumes = {
    app-config = {
      config_map = {
        name = "reporting-worker-config"
        items = {
          "config.yaml" = {}
        }
      }
    }
    tls-certs = {
      secret = {
        secret_name = "reporting-worker-tls"
      }
    }
  }

  containers = {
    worker = {
      image = "internal-registry.example.com/reporting-worker:2.0.0"
      resources = {
        requests = { cpu = "100m", memory = "128Mi" }
        limits   = { cpu = "250m", memory = "256Mi" }
      }
      volume_mounts = {
        "/etc/reporting-worker" = { name = "app-config", read_only = true }
        "/etc/tls"              = { name = "tls-certs", read_only = true }
      }
    }
  }
}
```

> ℹ️ `items."config.yaml" = {}` projects the ConfigMap's own `config.yaml` key to a file of the same
> name — the map key doubles as the source key, defaulting `path` to that same string.
</details>

<details><summary><strong>7 · empty_dir and host_path volumes</strong></summary>

```hcl
module "app_with_local_volumes" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "node-diagnostics-agent"
    namespace = "platform-tooling"
  }

  selector_labels = {
    "app.kubernetes.io/name" = "node-diagnostics-agent"
  }

  volumes = {
    scratch = {
      empty_dir = {
        medium     = "Memory"
        size_limit = "128Mi"
      }
    }
    docker-socket = {
      host_path = {
        path = "/var/run/docker.sock"
        type = "Socket"
      }
    }
  }

  containers = {
    agent = {
      image = "internal-registry.example.com/node-diagnostics-agent:1.0.0"
      resources = {
        requests = { cpu = "50m", memory = "64Mi" }
        limits   = { cpu = "100m", memory = "128Mi" }
      }
      volume_mounts = {
        "/tmp/scratch"         = { name = "scratch" }
        "/var/run/docker.sock" = { name = "docker-socket" }
      }
    }
  }
}
```

> 🔒 `host_path` mounts a path from the **node's** filesystem — review any use of it with the same
> scrutiny as a `privileged` container. This module does not block it outright; see
> `variables.tf`'s `volumes` description for the full callout.
</details>

<details><summary><strong>8 · Generous resource footprint for a batch workload</strong></summary>

```hcl
module "batch_processor" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "batch-processor"
    namespace = "batch-processing"
  }

  selector_labels = {
    "app.kubernetes.io/name" = "batch-processor"
  }

  replicas = 3

  containers = {
    worker = {
      image = "internal-registry.example.com/batch-processor:5.2.0"
      resources = {
        requests = { cpu = "2", memory = "4Gi", ephemeral_storage = "1Gi" }
        limits   = { cpu = "4", memory = "8Gi", ephemeral_storage = "2Gi" }
      }
    }
  }
}
```

> ⚠️ `cpu`/`memory` are required in both `requests` and `limits` for every container in this module —
> `ephemeral_storage` remains optional, as shown by its omission from `limits` being unnecessary
> here (it is set on both, but could be set on neither without failing validation).
</details>

<details><summary><strong>9 · Opting out of a secure default (root filesystem write access)</strong></summary>

```hcl
module "legacy_app_needs_writable_root" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "legacy-monolith"
    namespace = "legacy"
  }

  selector_labels = {
    "app.kubernetes.io/name" = "legacy-monolith"
  }

  containers = {
    app = {
      image = "internal-registry.example.com/legacy-monolith:0.9.0"
      resources = {
        requests = { cpu = "500m", memory = "1Gi" }
        limits   = { cpu = "1", memory = "2Gi" }
      }
      security_context = {
        read_only_root_filesystem = false # legacy image writes to /app/tmp at runtime
      }
    }
  }
}
```

> ⚠️ The caller must type extra characters to get the risky behavior — `read_only_root_filesystem`
> defaults `true`; every other secure default (`run_as_non_root`, `allow_privilege_escalation`,
> `privileged`, `capabilities.drop`) is still locked down in this example, since only the one field
> that genuinely needed an opt-out was overridden.
</details>

<details><summary><strong>10 · Node placement — node_selector, tolerations, and affinity</strong></summary>

```hcl
module "app_on_dedicated_nodes" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "gpu-inference-service"
    namespace = "ml-platform"
  }

  selector_labels = {
    "app.kubernetes.io/name" = "gpu-inference-service"
  }

  node_selector = {
    "workload-type" = "gpu"
  }

  tolerations = [
    {
      key      = "dedicated"
      operator = "Equal"
      value    = "gpu"
      effect   = "NoSchedule"
    }
  ]

  pod_anti_affinity = {
    preferred = [
      {
        weight = 100
        pod_affinity_term = {
          topology_key = "kubernetes.io/hostname"
          label_selector = {
            match_labels = { "app.kubernetes.io/name" = "gpu-inference-service" }
          }
        }
      }
    ]
  }

  containers = {
    app = {
      image = "internal-registry.example.com/gpu-inference-service:1.0.0"
      resources = {
        requests = { cpu = "2", memory = "8Gi" }
        limits   = { cpu = "4", memory = "16Gi" }
      }
    }
  }
}
```

> 💡 `pod_anti_affinity.preferred` spreads replicas across distinct nodes without hard-failing
> scheduling if no such placement is available — see `required` for a hard constraint.
</details>

<details><summary><strong>11 · Spreading replicas across availability zones</strong></summary>

```hcl
module "app_spread_across_zones" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "member-portal-web"
    namespace = "member-portal"
  }

  selector_labels = {
    "app.kubernetes.io/name" = "member-portal-web"
  }

  replicas = 6

  topology_spread_constraints = [
    {
      max_skew             = 1
      topology_key         = "topology.kubernetes.io/zone"
      when_unsatisfiable   = "DoNotSchedule"
      match_label_selector = { "app.kubernetes.io/name" = "member-portal-web" }
    }
  ]

  containers = {
    web = {
      image = "internal-registry.example.com/member-portal-web:7.4.0"
      resources = {
        requests = { cpu = "250m", memory = "256Mi" }
        limits   = { cpu = "500m", memory = "512Mi" }
      }
      ports = {
        http = { container_port = 8080 }
      }
    }
  }
}
```

> ⚠️ `when_unsatisfiable = "DoNotSchedule"` is a hard constraint — a zone outage that leaves too few
> schedulable zones can leave Pods `Pending`. Use `"ScheduleAnyway"` for a soft preference instead.
</details>

<details><summary><strong>12 · Recreate strategy for a workload that cannot run two versions concurrently</strong></summary>

```hcl
module "single-writer-service" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "ledger-reconciler"
    namespace = "ledger"
  }

  selector_labels = {
    "app.kubernetes.io/name" = "ledger-reconciler"
  }

  strategy = {
    type = "Recreate"
  }

  containers = {
    app = {
      image = "internal-registry.example.com/ledger-reconciler:1.1.0"
      resources = {
        requests = { cpu = "500m", memory = "512Mi" }
        limits   = { cpu = "1", memory = "1Gi" }
      }
    }
  }
}
```

> ⚠️ `Recreate` tears down every old Pod before creating new ones — expect a brief full outage on
> every rollout. Reserve this for workloads that genuinely cannot tolerate two versions running
> concurrently (e.g. exclusive-writer singletons), not as a default choice.
</details>

<details><summary><strong>13 · Graceful shutdown via a preStop lifecycle hook</strong></summary>

```hcl
module "app_with_graceful_shutdown" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "checkout-api"
    namespace = "checkout"
  }

  selector_labels = {
    "app.kubernetes.io/name" = "checkout-api"
  }

  termination_grace_period_seconds = 45

  containers = {
    app = {
      image = "internal-registry.example.com/checkout-api:6.0.0"
      resources = {
        requests = { cpu = "250m", memory = "256Mi" }
        limits   = { cpu = "500m", memory = "512Mi" }
      }
      lifecycle = {
        pre_stop = {
          exec = { command = ["/bin/sh", "-c", "sleep 10"] }
        }
      }
    }
  }
}
```

> 💡 The `preStop` sleep gives in-flight requests time to drain before SIGTERM is sent — pair it with
> a `termination_grace_period_seconds` comfortably longer than the sleep duration, as shown here.
</details>

<details><summary><strong>14 · Composing with an HPA (documenting the expected drift)</strong></summary>

```hcl
module "autoscaled_app" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "search-api"
    namespace = "search"
  }

  selector_labels = {
    "app.kubernetes.io/name" = "search-api"
  }

  replicas = 2 # only the *initial* count once an HPA targets this Deployment — see below

  containers = {
    app = {
      image = "internal-registry.example.com/search-api:3.3.0"
      resources = {
        requests = { cpu = "500m", memory = "512Mi" }
        limits   = { cpu = "1", memory = "1Gi" }
      }
    }
  }
}

# The caller composing this module with terraform-kubernetes-horizontal-pod-autoscaler applies this
# lifecycle block on their own reference to the Deployment resource this module creates — this
# module does not bake it in itself, since doing so would silently hide real drift for callers who
# are *not* using an HPA:
#
# lifecycle {
# ignore_changes = [spec[0].replicas]
# }
```

> ⚠️ Once `terraform-kubernetes-horizontal-pod-autoscaler` targets this Deployment's `name` output, the
> HPA controller rewrites `spec.replicas` outside Terraform's control. This is expected, not a bug —
> see Troubleshooting.
</details>

<details><summary><strong>15 · 🏗️ End-to-end composition — namespace, ServiceAccount, ConfigMap, and Secret wired in</strong></summary>

Wires four sibling modules' real outputs into this module's inputs — the mandatory closing example.

```hcl
module "reporting_namespace" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-namespace.git?ref=v1.0.0"

  metadata = {
    name = "reporting"
  }
}

module "reporting_sa" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-service-account.git?ref=v1.0.0"

  metadata = {
    name      = "reporting-api"
    namespace = module.reporting_namespace.name
  }
}

module "reporting_config" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-config-map.git?ref=v1.0.0"

  metadata = {
    name      = "reporting-api-config"
    namespace = module.reporting_namespace.name
  }

  data = {
    "LOG_FORMAT" = "json"
  }
}

module "reporting_db_secret" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-secret.git?ref=v1.0.0"

  metadata = {
    name      = "reporting-api-db-credentials"
    namespace = module.reporting_namespace.name
  }

  data = {
    password = "REPLACE_ME" # dev/test convenience only — see terraform-kubernetes-secret's 🔒 callout
  }
}

module "reporting_api" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-deployment.git?ref=v1.0.0"

  metadata = {
    name      = "reporting-api"
    namespace = module.reporting_namespace.name
  }

  selector_labels = {
    "app.kubernetes.io/name" = "reporting-api"
  }

  service_account_name = module.reporting_sa.name

  containers = {
    app = {
      image = "internal-registry.example.com/reporting-api:1.4.2"

      resources = {
        requests = { cpu = "250m", memory = "256Mi" }
        limits   = { cpu = "500m", memory = "512Mi" }
      }

      ports = {
        http = { container_port = 8080 }
      }

      env_from = [
        { config_map_ref = { name = module.reporting_config.name } },
      ]

      env = {
        DB_PASSWORD = {
          value_from = {
            secret_key_ref = {
              name = module.reporting_db_secret.name
              key  = "password"
            }
          }
        }
      }
    }
  }
}
```

> 💡 Every reference above (`module.reporting_namespace.name`, `.reporting_sa.name`,
> `.reporting_config.name`, `.reporting_db_secret.name`) is a real, already-authored sibling
> module's output — nothing here is hypothetical.
</details>

## 📥 Inputs

**Identity & Pod-template shape**

| Variable | Type | Default | Required |
|---|---|---|---|
| `metadata` | `object({ name, namespace, labels, annotations })` | — | yes |
| `selector_labels` | `map(string)` | — | yes (non-empty) |
| `pod_template_labels` | `map(string)` | `{}` | no |
| `pod_template_annotations` | `map(string)` | `{}` | no |
| `containers` | `map(object(...))` keyed by container name | — | yes (non-empty) |
| `init_containers` | `map(object(...))` keyed by container name | `{}` | no |
| `volumes` | `map(object(...))` keyed by volume name | `{}` | no |

**Deployment spec scalars**

| Variable | Type | Default |
|---|---|---|
| `replicas` | `number` | `1` |
| `min_ready_seconds` | `number` | `0` |
| `paused` | `bool` | `false` |
| `progress_deadline_seconds` | `number` | `600` |
| `revision_history_limit` | `number` | `10` |
| `strategy` | `object({ type, rolling_update })` | `{}` (→ RollingUpdate 25%/25%) |
| `wait_for_rollout` | `bool` | `true` |
| `timeouts` | `object({ create, update, delete })` | `{}` |

**Pod spec — identity, placement, security**

| Variable | Type | Default |
|---|---|---|
| `service_account_name` | `optional(string)` | `null` |
| `automount_service_account_token` | `bool` | `false` |
| `image_pull_secrets` | `list(string)` | `[]` |
| `dns_policy` | `string` (validated) | `"ClusterFirst"` |
| `dns_config` | `object({...})` | `null` |
| `node_selector` | `map(string)` | `{}` |
| `termination_grace_period_seconds` | `number` | `30` |
| `priority_class_name` | `optional(string)` | `null` |
| `scheduler_name` | `optional(string)` | `null` |
| `runtime_class_name` | `optional(string)` | `null` |
| `hostname` / `subdomain` | `optional(string)` | `null` |
| `enable_service_links` | `bool` | `false` |
| `share_process_namespace` | `bool` | `false` |
| `host_aliases` | `map(object({ hostnames }))` keyed by IP | `{}` |
| `readiness_gates` | `list(string)` | `[]` |
| `tolerations` | `list(object(...))` | `[]` |
| `topology_spread_constraints` | `list(object(...))` | `[]` |
| `node_affinity` / `pod_affinity` / `pod_anti_affinity` | `object({...})` | `null` |
| `pod_security_context` | `object({...})` | `{}` (→ `run_as_non_root = true`) |

<details><summary>Full <code>object</code> schemas</summary>

```hcl
variable "containers" {
 type = map(object({
 image = string
 command = optional(list(string))
 args = optional(list(string))
 working_dir = optional(string)
 image_pull_policy = optional(string, "IfNotPresent")
 tty = optional(bool, false)
 stdin = optional(bool, false)
 stdin_once = optional(bool, false)
 termination_message_path = optional(string)
 termination_message_policy = optional(string)
 restart_policy = optional(string)

 resources = object({
 requests = object({ cpu = optional(string), memory = optional(string), ephemeral_storage = optional(string) })
 limits = object({ cpu = optional(string), memory = optional(string), ephemeral_storage = optional(string) })
 })

 security_context = optional(object({
 run_as_non_root = optional(bool, true)
 allow_privilege_escalation = optional(bool, false)
 read_only_root_filesystem = optional(bool, true)
 privileged = optional(bool, false)
 run_as_user = optional(string)
 run_as_group = optional(string)
 capabilities = optional(object({ add = optional(list(string), []), drop = optional(list(string), ["ALL"]) }), { drop = ["ALL"] })
 seccomp_profile = optional(object({ type = optional(string, "RuntimeDefault"), localhost_profile = optional(string) }), {})
 se_linux_options = optional(object({ level = optional(string), role = optional(string), type = optional(string), user = optional(string) }))
 }), {})

 env = optional(map(object({ value = optional(string), value_from = optional(object({... })) })), {})
 env_from = optional(list(object({ prefix = optional(string), config_map_ref = optional(object({...})), secret_ref = optional(object({...})) })), [])
 ports = optional(map(object({ container_port = number, protocol = optional(string, "TCP"), host_port = optional(number), host_ip = optional(string) })), {})
 volume_mounts = optional(map(object({ name = string, sub_path = optional(string), sub_path_expr = optional(string), read_only = optional(bool, false), mount_propagation = optional(string) })), {})
 volume_devices = optional(map(object({ name = string })), {})

 liveness_probe = optional(object({... }))
 readiness_probe = optional(object({... }))
 startup_probe = optional(object({... }))
 lifecycle = optional(object({ post_start = optional(object({...})), pre_stop = optional(object({...})) }))
 }))
}
```

*(See `variables.tf` for the full expansion of every nested `object` — probes, `env.value_from`'s
four ref types, and the `volumes` map's five source types are each documented in full there with
inline Kubernetes-specific notes.)*
</details>

## 🧾 Outputs

| Output | Description | Sensitive |
|---|---|---|
| `id` | Terraform resource id — **primary_output** | no |
| `uid` | Kubernetes API server UID | no |
| `name` | `metadata.name` | no |
| `namespace` | `metadata.namespace` | no |
| `labels` | Deployment object's own `metadata.labels` | no |
| `annotations` | Deployment object's own `metadata.annotations` | no |
| `pod_template_labels` | `merge(selector_labels, pod_template_labels)` | no |
| `selector_labels` | rendered `spec.selector.match_labels` | no |
| `replicas` | rendered `spec.replicas` (string); drifts under an HPA | no |

No output in this module carries Secret payload content — containers reference Secrets by name only.

## 🧠 Architecture Notes

- **The containers/init_containers/volumes `for_each` pattern**: `containers` and `init_containers`
 are `map(object(...))` keyed by container name — the map key *is* the name, never duplicated as an
 attribute — matching the Kubernetes API's own name-uniqueness constraint within a Pod spec exactly.
 `volumes` is keyed by volume name the same way. One level deeper, `env` is keyed by env-var name
 (same reasoning), `ports` is keyed by a caller-chosen logical port name (this module always renders
 `name = <map key>`), and `volume_mounts`/`volume_devices` are keyed by `mount_path`/`device_path` —
 the field the Kubernetes API *actually* enforces uniqueness on per-container, not the volume name,
 since one volume can legally be mounted at two different paths. `env_from` stays a plain list
 because the live schema's own precedence behavior ("a later source's key wins") is genuinely
 order-sensitive. **Sibling composites (`terraform-kubernetes-stateful-set`, `-daemon-set`, `-job`,
 `-cron-job`) mirror this exact pattern.**
- **Two distinct `security_context` levels, never collapsed into one type**: `pod_security_context`
 (Pod-level — `fs_group` and friends) and each container's own `security_context` (the
 `run_as_non_root`/`allow_privilege_escalation`/`read_only_root_filesystem` trio). A caller sets
 `fs_group` once at the Pod level while each container's `run_as_non_root` can differ per container.
- **`spec.selector` immutability**: enforced structurally, not just documented — this module derives
 both the selector and the Pod template's labels from one `selector_labels` input via
 `merge(var.selector_labels, var.pod_template_labels)`, so the selector is always a strict subset of
 the template's labels. The immutability risk that remains is *changing* `selector_labels` itself
 after creation, which the Kubernetes API rejects at `apply` (see Troubleshooting).
- **`for_each` key stability**: renaming a container, volume, env var, or mount path key is a
 destroy + create for that one entry, not a rename — the Kubernetes API has no rename primitive
 either, so this is not a Terraform limitation this module could design around.
- **Secret/ConfigMap handling**: this module never creates a ConfigMap, Secret, or PVC — every
 reference (`env_from.config_map_ref.name`, `env.value_from.secret_key_ref.name`,
 `volumes.*.secret.secret_name`, `volumes.*.persistent_volume_claim.claim_name`) is a name-only
 reference to an object provisioned by a sibling module. `plan` cannot verify the referenced object
 exists; a typo'd name plans clean and fails only at `apply`.
- **`terraform destroy` on the target namespace cascades to this Deployment** (and every other
 namespaced object inside it) whether or not Terraform manages all of them — a Namespace-level
 behavior, not specific to this module.

## 🧱 Design Principles

Rows from this suite's secure-defaults convention applicable to this module:

| Concern | Insecure default (upstream API) | This module's default | Opt-out |
|---|---|---|---|
| Pod: run as root | Unset → often root in the image | `security_context.run_as_non_root = true` (per container) | `run_as_non_root = false` |
| Pod: privilege escalation | Unset → allowed | `security_context.allow_privilege_escalation = false` | set `true` |
| Pod: root filesystem | Unset → writable | `security_context.read_only_root_filesystem = true` | set `false` |
| Pod: privileged containers | Unset → not privileged (already safe upstream) | `privileged = false` (explicit) | set `true` |
| ServiceAccount token automount | Unset → provider injects `true` (verified via this module's own plan sanity check — see "✅ Provider / Versions") | `automount_service_account_token = false`, rendered explicitly | set `true` |
| Resource requests/limits | Unset → unbounded | `resources.requests`/`resources.limits` are **required** object fields; `cpu`+`memory` both mandatory in each | none — hard requirement, not a toggle |
| `hostNetwork`/`hostPID`/`hostIPC` | Unset → false (already safe upstream) | Pinned `false`, **not exposed as variables** | not exposed; use a separate privileged-variant module |
| Image pull policy | Varies by tag | `IfNotPresent` explicit | `Always` / `Never` |

## 🚀 Runbook

```bash
terraform init -backend=false
terraform validate
terraform fmt -check
```

Pin `?ref=v1.0.0` in every `source =` line — never a branch. This library is plan-only: a human
applies from CI after review, and no step in authoring this module ever runs `terraform apply`.

## 🧪 Testing

`terraform validate` and `terraform fmt -check` prove HCL syntax, required-field presence, and this
module's `object` type conformance and `validation {}` blocks offline — for example, that every
container sets `resources.requests.cpu`/`memory` and `resources.limits.cpu`/`memory`, that
`image_pull_policy` is one of the three legal values, and that every `env_from` entry sets exactly
one of `config_map_ref`/`secret_ref`.

A `terraform plan` against a minimal `tfvars` (no real cluster required for a from-empty-state
create) additionally proves the full HCL shape renders without structural errors — this is how this
module's own authoring caught the `automount_service_account_token` provider quirk documented above.

Neither `validate`/`fmt` nor an offline `plan` can catch: whether the target namespace or any
referenced ConfigMap/Secret/PVC/ServiceAccount/PriorityClass actually exists on the target cluster
(`apply` time only), whether the Terraform execution identity's RBAC actually permits the verbs in
"🔑 Required RBAC Permissions" (`apply` time only), whether an admission controller or mutating
webhook rejects the rendered Pod spec (`apply` time only — `plan` succeeds regardless), or whether
`spec.selector` changed in a way the API server will reject (previewed as an in-place update by
`plan`, rejected only at `apply`).

## 💬 Example Output

```
$ terraform output

id = "reporting/reporting-api"
name = "reporting-api"
namespace = "reporting"
pod_template_labels = {
 "app.kubernetes.io/name" = "reporting-api"
}
replicas = "1"
selector_labels = {
 "app.kubernetes.io/name" = "reporting-api"
}
uid = "3f2504e0-4f89-11d3-9a0c-0305e82c3301"
```

## 🔍 Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Namespace stuck in `Terminating`, and this Deployment (along with everything else in the namespace) never actually gets deleted | A resource inside the namespace has a finalizer that never resolves (common with certain admission webhooks or CRD-backed resources) — a Namespace-level failure mode, not specific to this module, but it blocks this module's own `terraform destroy` from completing | Identify the stuck resource (`kubectl get namespace <ns> -o json` under `status.conditions`); as a last resort, `kubectl patch namespace <ns> -p '{"spec":{"finalizers":[]}}' --type=merge` — this can orphan resources the finalizer was protecting, so treat it as a recovery step, not routine practice |
| `terraform apply` fails with `Deployment.apps "<name>" is invalid: spec.selector: Invalid value:...: field is immutable` | `selector_labels` was changed after creation — `spec.selector` is immutable in the live Kubernetes API even though the provider schema does not mark it `ForceNew`, so `plan` did not preview it as a replace | Revert `selector_labels`, or accept that changing it requires destroying and recreating the Deployment (and every Pod it owns) under a new name/selector combination |
| `terraform plan` succeeds and `apply` reports success, but the Deployment's Pods never reach `Ready` | An admission controller or mutating webhook rejected the rendered Pod spec, a probe is failing, image pull is failing, or a referenced ConfigMap/Secret/PVC does not actually exist in the namespace — none of these are visible to `plan`, which only validates HCL shape and type conformance, not live cluster admission | `kubectl describe pod` / `kubectl get events -n <namespace>` to find the specific rejection reason; this module's `plan` cannot preview any of these apply-time-only failure modes |
| `spec.replicas` keeps drifting back to a different value than `var.replicas` on every subsequent `plan` | An HPA (`terraform-kubernetes-horizontal-pod-autoscaler`) targets this Deployment and is actively rewriting `spec.replicas` outside Terraform's control — expected, not a bug | Apply `lifecycle { ignore_changes = [spec[0].replicas] }` on the caller's own reference to this module's Deployment resource — this module does not bake that in itself, since doing so would hide real drift from callers not using an HPA |
| A Pod created by this Deployment always has its ServiceAccount token mounted, even though the referenced ServiceAccount defaults `automount_service_account_token = false` | This module's `automount_service_account_token` variable was explicitly overridden to `true`, or (in versions of this module predating the fix documented in "✅ Provider / Versions") the field was left unset, which the `hashicorp/kubernetes` provider defaults to `true` regardless of the ServiceAccount's own setting | Set `automount_service_account_token = false` explicitly (the module default) and confirm the ServiceAccount reference is correct; do not rely on leaving the field unset to inherit the ServiceAccount's setting — verified not to work in this provider version |
| `terraform apply` blocks for a long time before failing | `wait_for_rollout = true` (the default) and the new Pod template can never become Ready (bad image tag, failing readiness probe, insufficient node capacity/quota) — the provider blocks until the rollout completes or its internal timeout is hit | Investigate the stuck rollout with `kubectl rollout status`/`kubectl describe`; set `wait_for_rollout = false` for CI contexts that want a fast `apply` backed by a separate external rollout-status check |
| `terraform apply` for this module hangs unexpectedly with no rollout-related cause | Provider `exec` auth plugin's short-lived token expired mid-`apply` (e.g. `az aks get-token`, `aws eks get-token`) | Re-authenticate at the caller's root module and re-run; this module has no auth configuration of its own to fix |

## 🔗 Related Docs

- [`kubernetes_deployment_v1` provider docs](https://registry.terraform.io/providers/hashicorp/kubernetes/latest/docs/resources/deployment_v1)
- `SCOPE.md` (this module) — RBAC permissions, prerequisites, consumes/emits, provider gotchas
- `terraform-kubernetes-namespace` — upstream dependency; supplies `metadata.namespace`
- `terraform-kubernetes-service-account`, `-role`, `-role-binding` — RBAC identity this module's Pods run as
- `terraform-kubernetes-config-map`, `-secret` — consumed by name via `env`/`env_from`/`volumes`
- `terraform-kubernetes-persistent-volume-claim`, `-priority-class` — consumed by name
- `terraform-kubernetes-service`, `-ingress` — consume this module's `name`/`pod_template_labels` outputs
- `terraform-kubernetes-horizontal-pod-autoscaler`, `-pod-disruption-budget` — operational controls layered on this module
- `terraform-kubernetes-stateful-set`, `-daemon-set`, `-job`, `-cron-job` — sibling composites mirroring this module's containers/init_containers/volumes `for_each` pattern verbatim
