# SCOPE.md — terraform-kubernetes-deployment

## Design intent
Wraps a single kubernetes_deployment_v1 keystone plus its Pod template's container, init-container,
and volume children as keyed for_each collections, so a caller assembles a production Deployment
without hand-nesting the full Pod spec.

## In scope
- kubernetes_deployment_v1 (single, keystone `this`)
- Pod template: containers (for_each map keyed by container name), init_containers (for_each map),
  volumes (for_each map)

## Out of scope / consumed by reference
- ConfigMaps and Secrets referenced by name in env/volume sources — created by
  terraform-kubernetes-config-map / terraform-kubernetes-secret, never by this module.
- ServiceAccount referenced by name — created by terraform-kubernetes-service-account.
- Namespace must already exist — created by terraform-kubernetes-namespace (recommended authoring
  order position 1; this module is position 5).

## Consumes
| Input | Type | Source module |
|---|---|---|
| metadata.namespace | string | terraform-kubernetes-namespace (name output) |
| service_account_name | optional(string) | terraform-kubernetes-service-account (name output) |
| containers[*].env[*].value_from.secret_key_ref.name | string | terraform-kubernetes-secret (name output) |
| containers[*].env_from[*].config_map_ref.name | string | terraform-kubernetes-config-map (name output) |

## 🔑 Required RBAC Permissions
Namespaced Role granting get, list, watch, create, update, patch, delete on deployments in apps,
scoped to the target namespace. No cluster-scoped permissions required.

## Kubernetes Prerequisites
Target namespace must exist. Any ConfigMap/Secret referenced by name must exist in the same
namespace before apply — plan does not validate cross-object references against live cluster
state, so a typo'd reference name plans clean and fails only at apply.

## Emits
| Output | Description | Consumed by |
|---|---|---|
| id | Terraform resource id (apiVersion/kind/namespace/name) | any module cross-referencing this Deployment |
| uid | Kubernetes API server UID, survives Terraform-side replace | audit/observability tooling |
| name | metadata.name | terraform-kubernetes-service (selector), terraform-kubernetes-horizontal-pod-autoscaler (target) |
| namespace | metadata.namespace | terraform-kubernetes-service, terraform-kubernetes-horizontal-pod-autoscaler (same-namespace cross-references) |
| pod_template_labels | the rendered selector/template labels map (merge of selector_labels + pod_template_labels) | terraform-kubernetes-service (selector input) |
| selector_labels | the exact spec.selector.match_labels rendered on this Deployment | audit/verification that a sibling Service's selector is a subset |
| labels | the Deployment object's own metadata.labels | audit/observability tooling |
| annotations | the Deployment object's own metadata.annotations | audit/observability tooling |
| replicas | the rendered spec.replicas (string) | audit/observability tooling; drifts under an active HPA — see Provider gotchas |

## Provider gotchas
- metadata.name and metadata.namespace are force-new.
- spec.selector is immutable after creation — confirmed against the live provider schema; the Kubernetes
  API rejects a selector change at apply time even though plan may not flag it as ForceNew.
- HPA-managed replicas will drift outside Terraform once an HPA targets this Deployment — see
  this suite's schema-notes appendix for the ignore_changes mitigation, applied by the caller
  composing this module with terraform-kubernetes-horizontal-pod-autoscaler.
- spec.replicas is typed String in the live schema ("to be able to distinguish between explicit
  zero and not specified") — this module accepts `replicas` as `number` for caller ergonomics and
  renders `tostring(var.replicas)` in main.tf.
- **spec.template.spec.automount_service_account_token defaults to `true` at plan/apply time when
  left unset, even though the live schema shows this attribute as plain `Optional` with no
  `Computed` flag and no `Default` key.** Discovered via this module's own `terraform plan` sanity
  check during initial authoring: with the field entirely absent from
  main.tf, `terraform plan` rendered `automount_service_account_token = true` on a brand-new Pod
  template. This is a hashicorp/kubernetes provider-internal behavior, not a Terraform-core or
  schema-declared default, and it silently overrides whatever `terraform-kubernetes-service-account`'s
  own automount setting resolved to for the referenced ServiceAccount, because an explicit Pod-level
  value (even one the provider injected rather than the caller typing it) wins over the
  ServiceAccount's default at admission time. This module now sets the field explicitly (default
  `false`) rather than leaving it unset — see the `automount_service_account_token` variable's
  description for the full writeup, and the README "Schema notes that bite" section.

## Design decisions
Container/volume/init-container collections are for_each maps keyed by name, not count-indexed
lists, matching the Kubernetes API's own uniqueness constraint on those fields (per this suite's
§"Why this provider's for_each-over-count convention bites harder than most").
