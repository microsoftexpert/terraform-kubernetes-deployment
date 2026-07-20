# terraform-kubernetes-deployment — variables.tf
#
# Schema verified against the live hashicorp/kubernetes ~> 3.2 (3.2.1) provider schema via the
# terraform-registry MCP (search_providers -> deployment_v1, providerDocID 12692181) and, because
# that response truncated on the full nested container/volume tree, the C:\tmp\kubernetes_schema
# `terraform providers schema -json` fallback per this suite's "Provider schema fallback" convention.
# All nested block names, Required/Optional/Computed flags, and types below were read directly out
# of that schema.json, not assumed from a sibling provider or an older schema.
#
# THE for_each PATTERN THIS MODULE ESTABLISHES FOR SIBLING COMPOSITES
# (terraform-kubernetes-stateful-set, -daemon-set, -job, -cron-job all mirror this verbatim):
# - `containers` and `init_containers` are map(object(...)) keyed by CONTAINER NAME. The map key
# *is* the container's `name` — it is never repeated as an attribute inside the object. This
# matches the Kubernetes API's own uniqueness constraint (container names must be unique within
# a Pod spec) exactly, so the Terraform map key and the rendered API object's identity can never
# diverge.
# - `volumes` is map(object(...)) keyed by VOLUME NAME, same reasoning.
# - Nested collections that themselves carry a natural API-enforced uniqueness key are *also*
# remodeled as maps, one level deeper: `env` (keyed by env var name), `ports` (keyed by a
# caller-chosen logical port name — this module always renders `name = <map key>` on the
# container port, so the map key IS the port's `name`), `volume_mounts` (keyed by `mount_path` —
# the field the Kubernetes API actually enforces uniqueness on per-container, NOT the volume
# name, since one volume can legally be mounted at two different paths), `volume_devices` (keyed
# by `device_path`, same reasoning as volume_mounts).
# - Nested collections with NO natural API-enforced uniqueness key, or where the upstream list is
# genuinely order-sensitive, stay as plain `list(object(...))`: `env_from` (order-sensitive — a
# later source's key wins over an earlier one, per the live schema's own documented behavior),
# `tolerations`, `topology_spread_constraint`, and every leaf array inside `affinity`
# (`match_expressions`, `node_selector_terms`, `preferred`/`required` entries). These have no
# field the Kubernetes API treats as unique, are typically small and static per environment, and
# remodeling them into caller-keyed maps would add nesting depth disproportionate to how often
# they are actually edited. This is a deliberate, narrower scope than the containers/volumes/env
# pattern above — see this module's SCOPE.md "Design decisions" and README "Architecture Notes".
# - Two DISTINCT `security_context` typed objects exist by design, never collapsed into one: a
# Pod-level `pod_security_context` (fs_group and friends — this module's own top-level variable)
# and a per-container `security_context` nested inside each entry of `containers`/
# `init_containers` (run_as_non_root / allow_privilege_escalation / read_only_root_filesystem —
# this suite's secure-defaults trio convention). A caller legitimately sets fs_group once at the Pod level
# while each container's run_as_non_root differs per container.
#
# DELIBERATELY OUT OF SCOPE FOR v1 (documented, not silently dropped — per this suite's provider-specific
# tail convention: "a resource not on the catalog table stays out of v1 unless a real, named consumer
# justifies it"):
# - `spec.template.spec.host_network` / `host_pid` / `host_ipc` — per this suite's secure-defaults
# table, these are pinned `false` in main.tf and are NOT exposed as variables at all in this base
# workload module. A caller needing host namespaces uses a separate, explicitly-named privileged
# variant module, never a flag on this standard module.
# - `spec.template.spec.automount_service_account_token` IS modeled here (see the
# `automount_service_account_token` variable below), despite this suite's general framing of
# automount behavior as "a ServiceAccount-module concern." The original design for this module
# left the field entirely unset on the theory that an absent Pod-level field falls through to the
# referenced ServiceAccount's own setting. That theory does NOT hold in practice: this module's
# `terraform plan` sanity check (per this suite's Post-module checklist) showed
# `automount_service_account_token = true` rendered on a brand-new Pod template even though the
# field is never assigned anywhere in main.tf — confirmed against the live schema fallback that
# this attribute is plain `Optional` with no `Computed`/`Default` key at all, so this is a
# provider-internal behavior (a known community-reported hashicorp/kubernetes quirk), not a
# Terraform-core or schema-declared default. Leaving the field unset therefore does not "fall
# through" to the ServiceAccount's own `automount_service_account_token = false` default — it
# silently forces `true` on every Pod this module creates, defeating the ServiceAccount module's
# secure default outright. This module now exposes the field directly, defaulting `false` to
# restore the intended secure-by-default posture; see that variable's description for the full
# writeup. See this module's README "Schema notes that bite" for the same finding.
# - `spec.template.spec.restart_policy` — present in the live schema, but the Kubernetes API
# rejects any Deployment Pod template whose `restartPolicy` is not `"Always"` (Deployments only
# ever restart failed containers in place; `OnFailure`/`Never` are legal only for Job/CronJob Pod
# templates). Exposing this as a variable would offer the caller two values that always fail at
# apply and one that always succeeds — main.tf hardcodes `"Always"` instead.
# - `spec.template.spec.active_deadline_seconds` — present in the schema but semantically aimed at
# run-to-completion workloads (it kills the Pod after N seconds regardless of container state).
# Applying it to a long-running Deployment Pod invites accidental self-termination. Deferred to
# the Job/CronJob composites, where this field belongs.
# - `spec.template.spec.node_name` — a manual-scheduling bypass (pins a Pod to one named node,
# skipping the scheduler entirely). Exposing it in a reusable workload module invites bypassing
# `node_selector`/`affinity`, which is the supported path for placement control in this library.
# - Volume sources beyond `config_map`, `secret`, `empty_dir`, `persistent_volume_claim`, and
# `host_path` (i.e. `aws_elastic_block_store`, `azure_disk`, `azure_file`, `ceph_fs`, `cinder`,
# `csi`, `downward_api`, `ephemeral`, `fc`, `flex_volume`, `flocker`, `gce_persistent_disk`,
# `git_repo`, `glusterfs`, `iscsi`, `local`, `nfs`, `photon_persistent_disk`, `projected`,
# `quobyte`, `rbd`, `vsphere_volume`) — all confirmed present in the live schema but out of scope
# for v1; the five modeled sources cover the day-to-day pattern this module targets. A caller
# needing e.g. `csi` or `projected` is a named-consumer case for a documented v2 extension, not a
# silent gap.
# - `spec.selector.match_expressions` (set-based label selectors) — Deployments in this catalog use
# simple equality selectors (`selector_labels`, below); set-based selector expressions are an edge
# case deferred for the same "resist scope creep" reason.
# - `affinity`'s `match_fields` and `namespace_selector` sub-blocks (present in the live schema
# under `node_affinity`/`pod_affinity`/`pod_anti_affinity`) — rarely used in practice; only the
# `match_expressions`/`match_labels` equality-selector path is modeled below.

variable "metadata" {
 description = <<-EOT
 Standard Kubernetes ObjectMeta for this Deployment. Shape:

 metadata = {
 name = string # required; force-new
 namespace = string # required; force-new
 labels = optional(map(string), {})
 annotations = optional(map(string), {})
 }

 Kubernetes-specific notes:
 - `name` and `namespace` are both force-new — confirmed via the live schema: the Kubernetes API
 has no in-place rename and no in-place namespace move for any resource, so neither can exist in
 the provider. Either change is destroy + create.
 - `namespace` is a required field on this resource's own `metadata.namespace` API field, not a
 provider auth concern (see this suite's Authentication model convention). The recommended calling pattern
 feeds this from `terraform-kubernetes-namespace`'s `name` output.
 - The target namespace must already exist — this module does not create one, and `plan` cannot
 verify live cluster state, so a namespace that does not yet exist fails only at `apply`.
 - `labels` and `annotations` here apply to the Deployment object itself, not the Pod template.
 Pod template labels/annotations are separate inputs (`pod_template_labels`,
 `pod_template_annotations`, below) because the two commonly diverge in practice (e.g. a
 Deployment-level `app.kubernetes.io/managed-by` label that has no reason to also land on every
 Pod).
 EOT

 type = object({
 name = string
 namespace = string
 labels = optional(map(string), {})
 annotations = optional(map(string), {})
 })

 nullable = false
}

variable "selector_labels" {
 description = <<-EOT
 Equality-based label selector for this Deployment (`spec.selector.match_labels`), and
 simultaneously the label set every Pod this Deployment creates is guaranteed to carry. Required,
 non-empty map(string) — Kubernetes rejects a Deployment with an empty selector.

 Kubernetes-specific notes:
 - `spec.selector` is immutable after creation — confirmed against the live schema's docs: the
 Kubernetes API rejects a selector change at `apply` time even though the provider schema does
 not mark the field `ForceNew`, so `plan` will not flag it. See this module's SCOPE.md "Provider
 gotchas" and the README Troubleshooting table.
 - This module does not expose a separate "pod template labels that happen to overlap the
 selector" footgun: `main.tf` always renders the Pod template's labels as
 `merge(var.selector_labels, var.pod_template_labels)`, so the selector is always a strict
 subset of the template's labels by construction. A caller cannot accidentally create a
 Deployment whose selector doesn't match its own Pods (the single most common hand-authored
 Deployment mistake).
 - Set-based selector expressions (`match_expressions`) are deliberately out of scope for v1 — see
 the file-level comment above.
 EOT

 type = map(string)

 nullable = false

 validation {
 condition = length(var.selector_labels) > 0
 error_message = "selector_labels must contain at least one entry — kubernetes_deployment_v1's spec.selector.match_labels cannot be empty."
 }
}

variable "pod_template_labels" {
 description = <<-EOT
 Additional labels merged onto the Pod template's metadata, alongside (never replacing)
 `selector_labels` — see that variable's description for why the merge is unconditional. Defaults
 to an empty map; the Kubernetes API applies no labels on its own when this is unset.
 EOT

 type = map(string)
 default = {}

 nullable = false
}

variable "pod_template_annotations" {
 description = "Annotations applied to the Pod template's metadata (`spec.template.metadata.annotations`) — e.g. a checksum annotation forcing a rollout when a mounted ConfigMap/Secret changes. Defaults to an empty map."
 type = map(string)
 default = {}

 nullable = false
}

variable "replicas" {
 description = <<-EOT
 Desired Pod replica count. Modeled here as `number` for caller ergonomics; rendered as
 `tostring(var.replicas)` in main.tf because the live schema types `spec.replicas` as `String`
 ("This is a string to be able to distinguish between explicit zero and not specified") — a
 provider quirk confirmed against the schema, not a typo in this module.

 Kubernetes-specific notes:
 - Once `terraform-kubernetes-horizontal-pod-autoscaler` targets this Deployment, the HPA controller
 rewrites `spec.replicas` outside Terraform's control — this is expected drift, not a bug. The
 caller composing this module with the HPA module applies
 `lifecycle { ignore_changes = [spec[0].replicas] }` on their own reference to this module's
 Deployment resource (this module does not bake that lifecycle block in itself, since doing so
 would silently hide real drift from callers who are *not* using an HPA). See README
 Troubleshooting.
 EOT

 type = number
 default = 1

 nullable = false

 validation {
 condition = var.replicas >= 0
 error_message = "replicas must be >= 0."
 }
}

variable "min_ready_seconds" {
 description = "spec.min_ready_seconds — minimum seconds a newly created Pod must be Ready, with no container crash, before it counts as available. Kubernetes default is 0 (available as soon as Ready); this module keeps that default explicit rather than relying on the upstream default."
 type = number
 default = 0

 nullable = false
}

variable "paused" {
 description = "spec.paused — when true, the Deployment controller does not process changes to the Pod template until unpaused. Defaults to false (matches upstream default)."
 type = bool
 default = false

 nullable = false
}

variable "progress_deadline_seconds" {
 description = "spec.progress_deadline_seconds — max seconds a rollout may run without progress before the Deployment reports ProgressDeadlineExceeded. Kubernetes default is 600; this module keeps that default explicit."
 type = number
 default = 600

 nullable = false
}

variable "revision_history_limit" {
 description = "spec.revision_history_limit — number of old ReplicaSets retained for rollback. Kubernetes default is 10; this module keeps that default explicit."
 type = number
 default = 10

 nullable = false
}

variable "strategy" {
 description = <<-EOT
 spec.strategy — the Deployment rollout strategy. Shape:

 strategy = {
 type = optional(string, "RollingUpdate") # "RollingUpdate" | "Recreate"
 rolling_update = optional({
 max_surge = optional(string, "25%") # int or percentage string
 max_unavailable = optional(string, "25%") # int or percentage string
 }, {})
 }

 `rolling_update` is only meaningful (and only rendered in main.tf) when `type = "RollingUpdate"`
 — the live schema's `rolling_update` block has no effect under `"Recreate"`, which tears down all
 old Pods before creating new ones.
 EOT

 type = object({
 type = optional(string, "RollingUpdate")
 rolling_update = optional(object({
 max_surge = optional(string, "25%")
 max_unavailable = optional(string, "25%")
 }), {})
 })

 default = {}
 nullable = false

 validation {
 condition = contains(["RollingUpdate", "Recreate"], var.strategy.type)
 error_message = "strategy.type must be one of: \"RollingUpdate\", \"Recreate\"."
 }
}

# ---------------------------------------------------------------------------------------------
# Pod template — containers / init_containers / volumes
# This is the pattern block sibling composite modules mirror verbatim. See the file-level comment
# at the top of this file for the full rationale.
# ---------------------------------------------------------------------------------------------

variable "containers" {
 description = <<-EOT
 Containers for the Pod template, keyed by CONTAINER NAME (the map key — never repeated as an
 attribute inside the object; main.tf renders `name = each.key`). At least one entry is required
 — a Pod with zero containers is rejected by the Kubernetes API.

 Per-entry shape:

 containers = {
 <container_name> = {
 image = string # required
 command = optional(list(string))
 args = optional(list(string))
 working_dir = optional(string)
 image_pull_policy = optional(string, "IfNotPresent") # Always|IfNotPresent|Never
 tty = optional(bool, false)
 stdin = optional(bool, false)
 stdin_once = optional(bool, false)
 termination_message_path = optional(string)
 termination_message_policy = optional(string) # File|FallbackToLogsOnError
 restart_policy = optional(string) # only "Always" is legal (native sidecar init containers); null otherwise

 resources = { # REQUIRED — see below
 requests = { cpu = optional(string), memory = optional(string), ephemeral_storage = optional(string) }
 limits = { cpu = optional(string), memory = optional(string), ephemeral_storage = optional(string) }
 }

 security_context = optional({ # container-level; see pod_security_context for the Pod-level block
 run_as_non_root = optional(bool, true)
 allow_privilege_escalation = optional(bool, false)
 read_only_root_filesystem = optional(bool, true)
 privileged = optional(bool, false)
 run_as_user = optional(string)
 run_as_group = optional(string)
 capabilities = optional({ add = optional(list(string), []), drop = optional(list(string), ["ALL"]) }, { drop = ["ALL"] })
 seccomp_profile = optional({ type = optional(string, "RuntimeDefault"), localhost_profile = optional(string) }, {})
 se_linux_options = optional({ level = optional(string), role = optional(string), type = optional(string), user = optional(string) })
 }, {})

 env = optional(map(object({ # keyed by env var name
 value = optional(string)
 value_from = optional(object({
 config_map_key_ref = optional(object({ name = string, key = string, optional = optional(bool) }))
 secret_key_ref = optional(object({ name = string, key = string, optional = optional(bool) }))
 field_ref = optional(object({ field_path = string, api_version = optional(string) }))
 resource_field_ref = optional(object({ resource = string, container_name = optional(string), divisor = optional(string) }))
 }))
 })), {})

 env_from = optional(list(object({ # order-sensitive; stays a list — see file-level comment
 prefix = optional(string)
 config_map_ref = optional(object({ name = string, optional = optional(bool) }))
 secret_ref = optional(object({ name = string, optional = optional(bool) }))
 })), [])

 ports = optional(map(object({ # keyed by logical port name; main.tf renders name = each.key
 container_port = number
 protocol = optional(string, "TCP")
 host_port = optional(number)
 host_ip = optional(string)
 })), {})

 volume_mounts = optional(map(object({ # keyed by mount_path (the API's real per-container uniqueness key)
 name = string # references a key in var.volumes
 sub_path = optional(string)
 sub_path_expr = optional(string)
 read_only = optional(bool, false)
 mount_propagation = optional(string)
 })), {})

 volume_devices = optional(map(object({ # keyed by device_path
 name = string # references a key in var.volumes
 })), {})

 liveness_probe = optional(<probe object — see below>)
 readiness_probe = optional(<probe object — see below>)
 startup_probe = optional(<probe object — see below>)
 lifecycle = optional(<lifecycle object — see below>)
 }
 }

 Probe object shape (identical for liveness_probe/readiness_probe/startup_probe):

 {
 initial_delay_seconds = optional(number)
 period_seconds = optional(number, 10)
 timeout_seconds = optional(number, 1)
 success_threshold = optional(number, 1)
 failure_threshold = optional(number, 3)
 exec = optional({ command = list(string) })
 http_get = optional({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) })
 tcp_socket = optional({ port = string })
 grpc = optional({ port = number, service = optional(string) })
 }

 Lifecycle object shape:

 {
 post_start = optional({ exec = optional({command=list(string)}), http_get = optional({...same as probe http_get...}), tcp_socket = optional({port=string}) })
 pre_stop = optional({ exec = optional({command=list(string)}), http_get = optional({...same as probe http_get...}), tcp_socket = optional({port=string}) })
 }

 This suite's hard requirement — `resources.requests` and `resources.limits` are REQUIRED object
 fields on every container (no `optional()` wrapper on the outer `resources` key, and no default):
 unbounded workloads are a shared-cluster stability risk, not a caller toggle. The `validation`
 block below additionally requires `cpu` AND `memory` to be non-null in BOTH `requests` and
 `limits` for every container — a structurally-present-but-empty `resources = { requests = {},
 limits = {} }` would satisfy the type system alone but not the actual intent of this rule, so the
 validation closes that gap. `ephemeral_storage` remains optional in both, since it is not the
 dimension this suite's requirement is aimed at.

 Secure-by-default per this suite's convention: `security_context.run_as_non_root` defaults `true`,
 `allow_privilege_escalation` defaults `false`, `read_only_root_filesystem` defaults `true`,
 `privileged` defaults `false` (explicit, not relied upon from the — already-safe — upstream
 default), and `capabilities.drop` defaults `["ALL"]`. A caller running an image that genuinely
 needs root, a writable root filesystem, or Linux capabilities must set those fields explicitly —
 the empty call produces the locked-down container.

 `image_pull_policy` defaults `"IfNotPresent"` per this suite's convention of baking in explicit defaults, rather than relying on the
 upstream Always-if-:latest/IfNotPresent-otherwise inference.
 EOT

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
 requests = object({
 cpu = optional(string)
 memory = optional(string)
 ephemeral_storage = optional(string)
 })
 limits = object({
 cpu = optional(string)
 memory = optional(string)
 ephemeral_storage = optional(string)
 })
 })

 security_context = optional(object({
 run_as_non_root = optional(bool, true)
 allow_privilege_escalation = optional(bool, false)
 read_only_root_filesystem = optional(bool, true)
 privileged = optional(bool, false)
 run_as_user = optional(string)
 run_as_group = optional(string)
 capabilities = optional(object({
 add = optional(list(string), [])
 drop = optional(list(string), ["ALL"])
 }), { drop = ["ALL"] })
 seccomp_profile = optional(object({
 type = optional(string, "RuntimeDefault")
 localhost_profile = optional(string)
 }), {})
 se_linux_options = optional(object({
 level = optional(string)
 role = optional(string)
 type = optional(string)
 user = optional(string)
 }))
 }), {})

 env = optional(map(object({
 value = optional(string)
 value_from = optional(object({
 config_map_key_ref = optional(object({ name = string, key = string, optional = optional(bool) }))
 secret_key_ref = optional(object({ name = string, key = string, optional = optional(bool) }))
 field_ref = optional(object({ field_path = string, api_version = optional(string) }))
 resource_field_ref = optional(object({ resource = string, container_name = optional(string), divisor = optional(string) }))
 }))
 })), {})

 env_from = optional(list(object({
 prefix = optional(string)
 config_map_ref = optional(object({ name = string, optional = optional(bool) }))
 secret_ref = optional(object({ name = string, optional = optional(bool) }))
 })), [])

 ports = optional(map(object({
 container_port = number
 protocol = optional(string, "TCP")
 host_port = optional(number)
 host_ip = optional(string)
 })), {})

 volume_mounts = optional(map(object({
 name = string
 sub_path = optional(string)
 sub_path_expr = optional(string)
 read_only = optional(bool, false)
 mount_propagation = optional(string)
 })), {})

 volume_devices = optional(map(object({
 name = string
 })), {})

 liveness_probe = optional(object({
 initial_delay_seconds = optional(number)
 period_seconds = optional(number, 10)
 timeout_seconds = optional(number, 1)
 success_threshold = optional(number, 1)
 failure_threshold = optional(number, 3)
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 grpc = optional(object({ port = number, service = optional(string) }))
 }))

 readiness_probe = optional(object({
 initial_delay_seconds = optional(number)
 period_seconds = optional(number, 10)
 timeout_seconds = optional(number, 1)
 success_threshold = optional(number, 1)
 failure_threshold = optional(number, 3)
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 grpc = optional(object({ port = number, service = optional(string) }))
 }))

 startup_probe = optional(object({
 initial_delay_seconds = optional(number)
 period_seconds = optional(number, 10)
 timeout_seconds = optional(number, 1)
 success_threshold = optional(number, 1)
 failure_threshold = optional(number, 3)
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 grpc = optional(object({ port = number, service = optional(string) }))
 }))

 lifecycle = optional(object({
 post_start = optional(object({
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 }))
 pre_stop = optional(object({
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 }))
 }))
 }))

 nullable = false

 validation {
 condition = length(var.containers) > 0
 error_message = "containers must contain at least one entry — a Pod template with zero containers is rejected by the Kubernetes API."
 }

 validation {
 condition = alltrue([
 for k, c in var.containers:
 c.resources.requests.cpu != null && c.resources.requests.memory != null &&
 c.resources.limits.cpu != null && c.resources.limits.memory != null
 ])
 error_message = "Every entry in containers must set resources.requests.cpu, resources.requests.memory, resources.limits.cpu, and resources.limits.memory — unbounded workloads are a hard requirement in this shared-cluster library, not a toggle."
 }

 validation {
 condition = alltrue([
 for k, c in var.containers: contains(["Always", "IfNotPresent", "Never"], c.image_pull_policy)
 ])
 error_message = "containers.<key>.image_pull_policy must be one of: \"Always\", \"IfNotPresent\", \"Never\"."
 }

 validation {
 condition = alltrue([
 for k, c in var.containers: c.restart_policy == null || c.restart_policy == "Always"
 ])
 error_message = "containers.<key>.restart_policy, when set, must be \"Always\" — this is the only legal value on a regular container (the native-sidecar restartPolicy feature); leave it null for the normal case."
 }

 validation {
 condition = alltrue([
 for k, c in var.containers:
 c.termination_message_policy == null || contains(["File", "FallbackToLogsOnError"], c.termination_message_policy)
 ])
 error_message = "containers.<key>.termination_message_policy, when set, must be one of: \"File\", \"FallbackToLogsOnError\"."
 }

 validation {
 condition = alltrue([
 for k, c in var.containers: alltrue([
 for ek, ev in c.env: ev.value == null || ev.value_from == null
 ])
 ])
 error_message = "containers.<key>.env.<name> must not set both value and value_from — the Kubernetes API accepts only one per environment variable."
 }

 validation {
 condition = alltrue([
 for k, c in var.containers: alltrue([
 for ei in c.env_from: (ei.config_map_ref != null) != (ei.secret_ref != null)
 ])
 ])
 error_message = "Every entry in containers.<key>.env_from must set exactly one of config_map_ref or secret_ref."
 }
}

variable "init_containers" {
 description = <<-EOT
 Init containers for the Pod template, keyed by CONTAINER NAME — identical object shape to
 `containers` (the live schema mirrors the container schema 1:1 for init containers, including
 probes and lifecycle hooks for the native-sidecar `restart_policy = "Always"` case). Defaults to
 an empty map; most Deployments have none.

 Kubernetes-specific notes:
 - Init containers run to completion, in the map's rendered order, before any regular container
 starts — UNLESS `restart_policy = "Always"` is set on an entry, which makes it a "native
 sidecar" that keeps running alongside the regular containers (a Kubernetes 1.28+ feature,
 confirmed present in the live schema's `restart_policy` field on `init_container`).
 - The same `resources.requests`/`resources.limits` hard-requirement validation applied to
 `containers` applies here too — an init container still consumes node-reservable resources for
 the duration it runs, and this library does not carve out an exemption for shorter-lived
 containers.
 EOT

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
 requests = object({
 cpu = optional(string)
 memory = optional(string)
 ephemeral_storage = optional(string)
 })
 limits = object({
 cpu = optional(string)
 memory = optional(string)
 ephemeral_storage = optional(string)
 })
 })

 security_context = optional(object({
 run_as_non_root = optional(bool, true)
 allow_privilege_escalation = optional(bool, false)
 read_only_root_filesystem = optional(bool, true)
 privileged = optional(bool, false)
 run_as_user = optional(string)
 run_as_group = optional(string)
 capabilities = optional(object({
 add = optional(list(string), [])
 drop = optional(list(string), ["ALL"])
 }), { drop = ["ALL"] })
 seccomp_profile = optional(object({
 type = optional(string, "RuntimeDefault")
 localhost_profile = optional(string)
 }), {})
 se_linux_options = optional(object({
 level = optional(string)
 role = optional(string)
 type = optional(string)
 user = optional(string)
 }))
 }), {})

 env = optional(map(object({
 value = optional(string)
 value_from = optional(object({
 config_map_key_ref = optional(object({ name = string, key = string, optional = optional(bool) }))
 secret_key_ref = optional(object({ name = string, key = string, optional = optional(bool) }))
 field_ref = optional(object({ field_path = string, api_version = optional(string) }))
 resource_field_ref = optional(object({ resource = string, container_name = optional(string), divisor = optional(string) }))
 }))
 })), {})

 env_from = optional(list(object({
 prefix = optional(string)
 config_map_ref = optional(object({ name = string, optional = optional(bool) }))
 secret_ref = optional(object({ name = string, optional = optional(bool) }))
 })), [])

 ports = optional(map(object({
 container_port = number
 protocol = optional(string, "TCP")
 host_port = optional(number)
 host_ip = optional(string)
 })), {})

 volume_mounts = optional(map(object({
 name = string
 sub_path = optional(string)
 sub_path_expr = optional(string)
 read_only = optional(bool, false)
 mount_propagation = optional(string)
 })), {})

 volume_devices = optional(map(object({
 name = string
 })), {})

 liveness_probe = optional(object({
 initial_delay_seconds = optional(number)
 period_seconds = optional(number, 10)
 timeout_seconds = optional(number, 1)
 success_threshold = optional(number, 1)
 failure_threshold = optional(number, 3)
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 grpc = optional(object({ port = number, service = optional(string) }))
 }))

 readiness_probe = optional(object({
 initial_delay_seconds = optional(number)
 period_seconds = optional(number, 10)
 timeout_seconds = optional(number, 1)
 success_threshold = optional(number, 1)
 failure_threshold = optional(number, 3)
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 grpc = optional(object({ port = number, service = optional(string) }))
 }))

 startup_probe = optional(object({
 initial_delay_seconds = optional(number)
 period_seconds = optional(number, 10)
 timeout_seconds = optional(number, 1)
 success_threshold = optional(number, 1)
 failure_threshold = optional(number, 3)
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 grpc = optional(object({ port = number, service = optional(string) }))
 }))

 lifecycle = optional(object({
 post_start = optional(object({
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 }))
 pre_stop = optional(object({
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 }))
 }))
 }))

 default = {}
 nullable = false

 validation {
 condition = alltrue([
 for k, c in var.init_containers:
 c.resources.requests.cpu != null && c.resources.requests.memory != null &&
 c.resources.limits.cpu != null && c.resources.limits.memory != null
 ])
 error_message = "Every entry in init_containers must set resources.requests.cpu, resources.requests.memory, resources.limits.cpu, and resources.limits.memory — unbounded workloads are a hard requirement in this shared-cluster library, not a toggle."
 }

 validation {
 condition = alltrue([
 for k, c in var.init_containers: contains(["Always", "IfNotPresent", "Never"], c.image_pull_policy)
 ])
 error_message = "init_containers.<key>.image_pull_policy must be one of: \"Always\", \"IfNotPresent\", \"Never\"."
 }

 validation {
 condition = alltrue([
 for k, c in var.init_containers: c.restart_policy == null || c.restart_policy == "Always"
 ])
 error_message = "init_containers.<key>.restart_policy, when set, must be \"Always\" — the only legal value (the native-sidecar restartPolicy feature); leave it null for a normal run-to-completion init container."
 }

 validation {
 condition = alltrue([
 for k, c in var.init_containers: alltrue([
 for ei in c.env_from: (ei.config_map_ref != null) != (ei.secret_ref != null)
 ])
 ])
 error_message = "Every entry in init_containers.<key>.env_from must set exactly one of config_map_ref or secret_ref."
 }
}

variable "volumes" {
 description = <<-EOT
 Volumes for the Pod template, keyed by VOLUME NAME (the map key — main.tf renders `name =
 each.key`). Referenced by `containers.<key>.volume_mounts.<mount_path>.name` /
 `volume_devices.<device_path>.name`. Defaults to an empty map.

 Per-entry shape — exactly one of the five source blocks must be set:

 volumes = {
 <volume_name> = {
 config_map = optional({
 name = string # ConfigMap's metadata.name
 optional = optional(bool, false)
 default_mode = optional(string)
 items = optional(map(object({ path = optional(string), mode = optional(string) })), {}) # map key = source key inside the ConfigMap
 })
 secret = optional({
 secret_name = string # Secret's metadata.name
 optional = optional(bool, false)
 default_mode = optional(string)
 items = optional(map(object({ path = optional(string), mode = optional(string) })), {})
 })
 empty_dir = optional({
 medium = optional(string) # "" | "Memory"
 size_limit = optional(string)
 })
 persistent_volume_claim = optional({
 claim_name = string
 read_only = optional(bool, false)
 })
 host_path = optional({
 path = string
 type = optional(string) # "" | Directory | DirectoryOrCreate | File | FileOrCreate | Socket | CharDevice | BlockDevice
 })
 }
 }

 Kubernetes-specific notes:
 - All five source types confirmed present on `spec.template.spec.volume` in the live schema
 (alongside ~20 cloud/legacy sources this module deliberately does not model — see the
 file-level comment at the top of this file).
 - `config_map`/`secret` `items.<key>` — the map key doubles as the source key selected from the
 ConfigMap/Secret; main.tf renders `key = each.key` and defaults `path = coalesce(item.path,
 each.key)` when the caller does not override `path`. This mirrors the containers/volumes
 map-key-is-identity pattern one level deeper.
 - `config_map.name` references a ConfigMap by name only — this module never creates the
 ConfigMap itself (see SCOPE.md "Out of scope / consumed by reference"); the recommended calling
 pattern feeds this from `terraform-kubernetes-config-map`'s `name` output. Same for `secret.
 secret_name` and `terraform-kubernetes-secret`'s `name` output.
 - `persistent_volume_claim.claim_name` references a PVC by name only; this module never creates
 the PVC. The recommended calling pattern feeds this from
 `terraform-kubernetes-persistent-volume-claim`'s `name` output.

 > 🔒 `host_path` mounts a path from the *node's* filesystem into the container — it is the one
 > volume source in this list with genuine security implications: a container with a writable
 > `host_path` mount can modify node-local state outside the Pod's own filesystem boundary, and
 > (combined with `security_context.privileged = true`, which this module still defaults `false`
 > for) is a common container-escape vector. This module does not block `host_path` outright — it
 > is a legitimate, common pattern for node-local tooling (e.g. mounting `/var/run/docker.sock`
 > for a DaemonSet-style sidecar) — but every use of it should be reviewed as carefully as a
 > `privileged` container would be. Enforcing an outright ban is a cluster policy (Pod Security
 > Admission / an admission webhook) concern, not something this module's type schema can decide
 > on the caller's behalf.
 EOT

 type = map(object({
 config_map = optional(object({
 name = string
 optional = optional(bool, false)
 default_mode = optional(string)
 items = optional(map(object({
 path = optional(string)
 mode = optional(string)
 })), {})
 }))
 secret = optional(object({
 secret_name = string
 optional = optional(bool, false)
 default_mode = optional(string)
 items = optional(map(object({
 path = optional(string)
 mode = optional(string)
 })), {})
 }))
 empty_dir = optional(object({
 medium = optional(string)
 size_limit = optional(string)
 }))
 persistent_volume_claim = optional(object({
 claim_name = string
 read_only = optional(bool, false)
 }))
 host_path = optional(object({
 path = string
 type = optional(string)
 }))
 }))

 default = {}
 nullable = false

 validation {
 condition = alltrue([
 for k, v in var.volumes:
 length(compact([
 v.config_map == null ? null: "x",
 v.secret == null ? null: "x",
 v.empty_dir == null ? null: "x",
 v.persistent_volume_claim == null ? null: "x",
 v.host_path == null ? null: "x",
 ])) == 1
 ])
 error_message = "Every entry in volumes must set exactly one of: config_map, secret, empty_dir, persistent_volume_claim, host_path."
 }

 validation {
 condition = alltrue([
 for k, v in var.volumes:
 v.empty_dir == null || v.empty_dir.medium == null || contains(["", "Memory"], v.empty_dir.medium)
 ])
 error_message = "volumes.<key>.empty_dir.medium, when set, must be \"\" or \"Memory\"."
 }
}

# ---------------------------------------------------------------------------------------------
# Pod spec — scalars, identity, placement, and the two security_context levels
# ---------------------------------------------------------------------------------------------

variable "service_account_name" {
 description = <<-EOT
 spec.template.spec.service_account_name — the ServiceAccount this Pod runs as. Optional (null
 means the namespace's `default` ServiceAccount). This module does not create the ServiceAccount
 and does not set `automount_service_account_token` itself — see the file-level "deliberately out
 of scope" comment. The recommended calling pattern feeds this from
 `terraform-kubernetes-service-account`'s `name` output.
 EOT

 type = string
 default = null
}

variable "automount_service_account_token" {
 description = <<-EOT
 spec.template.spec.automount_service_account_token — whether the ServiceAccount token is
 automounted into this Pod. Defaults `false`, matching this suite's secure-defaults convention.

 DESIGN HISTORY (documented per the "resist scope creep... unless a real, named consumer
 justifies it" spirit — this is the named consumer): this field was originally left unset
 entirely, on the theory that an absent Pod-spec-level value falls through to whatever
 `terraform-kubernetes-service-account`'s own `automount_service_account_token` input resolved to
 for the referenced ServiceAccount (that module defaults it `false` too). This module's own
 `terraform plan` sanity check disproved that theory: with the field completely absent from
 main.tf, `terraform plan` rendered `automount_service_account_token = true` on a brand-new Pod
 template. Cross-checked against the live schema fallback: this attribute is plain `Optional`
 with no `Computed` flag and no `Default` key — so `true` is not a Terraform-schema-declared
 default at all, it is a hashicorp/kubernetes provider-internal behavior (a known
 community-reported quirk, not something this module's own code introduced). Once the Pod spec
 carries an explicit `true` (even one the provider injected rather than the caller typing it),
 it wins over the ServiceAccount's own setting at admission time, because Kubernetes resolves an
 explicit Pod-level value before falling back to the ServiceAccount default. Leaving the field
 unset therefore silently re-enables token automounting regardless of how carefully the
 ServiceAccount module is configured — exactly the failure mode this suite's secure-defaults convention
 exists to prevent. This module now sets the field explicitly rather than trusting the fallthrough.
 EOT

 type = bool
 default = false

 nullable = false
}

variable "image_pull_secrets" {
 description = "Names of Secrets (type kubernetes.io/dockerconfigjson) used to pull container images, rendered as `spec.template.spec.image_pull_secrets`. A plain list of names — the Kubernetes API imposes no ordering or uniqueness semantics across entries here beyond the referenced Secret names themselves. Defaults to an empty list."
 type = list(string)
 default = []

 nullable = false
}

variable "dns_policy" {
 description = "spec.template.spec.dns_policy. Kubernetes default is \"ClusterFirst\"; this module keeps that default explicit."
 type = string
 default = "ClusterFirst"

 nullable = false

 validation {
 condition = contains(["ClusterFirst", "ClusterFirstWithHostNet", "Default", "None"], var.dns_policy)
 error_message = "dns_policy must be one of: \"ClusterFirst\", \"ClusterFirstWithHostNet\", \"Default\", \"None\"."
 }
}

variable "dns_config" {
 description = <<-EOT
 spec.template.spec.dns_config — custom DNS settings, only rendered when non-null. Shape:

 dns_config = {
 nameservers = optional(list(string), [])
 searches = optional(list(string), [])
 options = optional(map(string), {}) # remodeled from the schema's option{name,value} list into a map keyed by name
 }
 EOT

 type = object({
 nameservers = optional(list(string), [])
 searches = optional(list(string), [])
 options = optional(map(string), {})
 })

 default = null
}

variable "node_selector" {
 description = "spec.template.spec.node_selector — simple label-based node placement constraint. Defaults to an empty map (no constraint)."
 type = map(string)
 default = {}

 nullable = false
}

variable "termination_grace_period_seconds" {
 description = "spec.template.spec.termination_grace_period_seconds. Kubernetes default is 30; this module keeps that default explicit."
 type = number
 default = 30

 nullable = false
}

variable "priority_class_name" {
 description = "spec.template.spec.priority_class_name — references a PriorityClass by name only; this module never creates one. The recommended calling pattern feeds this from terraform-kubernetes-priority-class's name output. Optional; null means the cluster default priority."
 type = string
 default = null
}

variable "scheduler_name" {
 description = "spec.template.spec.scheduler_name — names an alternate scheduler. Optional; null uses the cluster's default scheduler."
 type = string
 default = null
}

variable "runtime_class_name" {
 description = "spec.template.spec.runtime_class_name — selects a container runtime configuration (e.g. gVisor, Kata). Optional; null uses the cluster default runtime. This is a cluster-side prerequisite Terraform cannot verify — see this module's SCOPE.md Kubernetes Prerequisites."
 type = string
 default = null
}

variable "hostname" {
 description = "spec.template.spec.hostname — overrides the Pod's hostname (visible inside the container, distinct from metadata.name). Optional."
 type = string
 default = null
}

variable "subdomain" {
 description = "spec.template.spec.subdomain — combined with hostname and a headless Service to give the Pod a fully qualified DNS name. Optional."
 type = string
 default = null
}

variable "enable_service_links" {
 description = "spec.template.spec.enable_service_links. Kubernetes' own default is true, which injects a SERVICE_HOST/SERVICE_PORT-style environment variable pair for every Service in the Pod's namespace into every container — a source of environment-variable clutter and minor information disclosure about unrelated Services that this library does not consider a safe default. This module defaults it false; a caller relying on legacy service-link env vars sets this true explicitly."
 type = bool
 default = false

 nullable = false
}

variable "share_process_namespace" {
 description = "spec.template.spec.share_process_namespace — when true, all containers in the Pod share one process namespace (each can see and signal the others' processes). Kubernetes default is false; this module keeps that default explicit."
 type = bool
 default = false

 nullable = false
}

variable "host_aliases" {
 description = <<-EOT
 Additional /etc/hosts entries injected into the Pod, keyed by IP address (spec.template.spec.
 host_aliases; the map key is the natural uniqueness field — one Pod-local /etc/hosts entry per
 IP). Shape:

 host_aliases = {
 "<ip>" = { hostnames = list(string) }
 }

 Defaults to an empty map.
 EOT

 type = map(object({
 hostnames = list(string)
 }))

 default = {}
 nullable = false
}

variable "readiness_gates" {
 description = "spec.template.spec.readiness_gate condition types — extra conditions the kubelet must observe as True before the Pod is considered Ready, beyond the built-in readiness probes. A plain list of condition_type strings. Defaults to an empty list (no extra gates)."
 type = list(string)
 default = []

 nullable = false
}

variable "tolerations" {
 description = <<-EOT
 spec.template.spec.toleration entries. No natural API-enforced uniqueness key exists across
 tolerations (the same taint key can legally appear more than once with different effects), so
 this stays a plain list — see the file-level comment for the full rationale. Shape per entry:

 {
 key = optional(string)
 operator = optional(string, "Equal") # "Equal" | "Exists"
 value = optional(string)
 effect = optional(string) # "" | NoSchedule | PreferNoSchedule | NoExecute
 toleration_seconds = optional(number)
 }

 Defaults to an empty list (no tolerations — the Pod tolerates no taints beyond Kubernetes'
 built-in default tolerations for node conditions).
 EOT

 type = list(object({
 key = optional(string)
 operator = optional(string, "Equal")
 value = optional(string)
 effect = optional(string)
 toleration_seconds = optional(number)
 }))

 default = []
 nullable = false

 validation {
 condition = alltrue([for t in var.tolerations: contains(["Equal", "Exists"], t.operator)])
 error_message = "Every entry in tolerations must set operator to \"Equal\" or \"Exists\"."
 }

 validation {
 condition = alltrue([for t in var.tolerations: t.effect == null || contains(["", "NoSchedule", "PreferNoSchedule", "NoExecute"], t.effect)])
 error_message = "tolerations.<n>.effect, when set, must be \"\", \"NoSchedule\", \"PreferNoSchedule\", or \"NoExecute\"."
 }
}

variable "topology_spread_constraints" {
 description = <<-EOT
 spec.template.spec.topology_spread_constraint entries — controls how Pods are spread across
 topology domains (zones, nodes). No natural uniqueness key across entries, so this stays a plain
 list — see the file-level comment. Shape per entry:

 {
 max_skew = number
 topology_key = string
 when_unsatisfiable = string # DoNotSchedule | ScheduleAnyway
 min_domains = optional(number)
 node_affinity_policy = optional(string)
 node_taints_policy = optional(string)
 match_label_selector = optional(map(string), {}) # remodeled label_selector.match_labels only — match_expressions deferred, see file-level comment
 }

 Defaults to an empty list (no spread constraint).
 EOT

 type = list(object({
 max_skew = number
 topology_key = string
 when_unsatisfiable = string
 min_domains = optional(number)
 node_affinity_policy = optional(string)
 node_taints_policy = optional(string)
 match_label_selector = optional(map(string), {})
 }))

 default = []
 nullable = false

 validation {
 condition = alltrue([for c in var.topology_spread_constraints: contains(["DoNotSchedule", "ScheduleAnyway"], c.when_unsatisfiable)])
 error_message = "Every entry in topology_spread_constraints must set when_unsatisfiable to \"DoNotSchedule\" or \"ScheduleAnyway\"."
 }
}

variable "node_affinity" {
 description = <<-EOT
 spec.template.spec.affinity.node_affinity — equality-based node placement preferences/
 requirements. Only the `match_expressions` (label-based) leaf path is modeled; `match_fields` is
 deliberately out of scope (rare in practice) — see the file-level comment. Null (the default)
 omits the block entirely. Shape:

 {
 required = optional({
 node_selector_terms = list({ match_expressions = list({ key = string, operator = string, values = optional(list(string), []) }) })
 })
 preferred = optional(list({
 weight = number
 preference = { match_expressions = list({ key = string, operator = string, values = optional(list(string), []) }) }
 }), [])
 }
 EOT

 type = object({
 required = optional(object({
 node_selector_terms = list(object({
 match_expressions = list(object({
 key = string
 operator = string
 values = optional(list(string), [])
 }))
 }))
 }))
 preferred = optional(list(object({
 weight = number
 preference = object({
 match_expressions = list(object({
 key = string
 operator = string
 values = optional(list(string), [])
 }))
 })
 })), [])
 })

 default = null
}

variable "pod_affinity" {
 description = <<-EOT
 spec.template.spec.affinity.pod_affinity — co-location preferences/requirements relative to other
 Pods' labels. `namespace_selector` and `match_fields` deliberately out of scope — see the
 file-level comment. Null (the default) omits the block entirely. Shape:

 {
 required = optional(list({ topology_key = string, namespaces = optional(list(string), []), label_selector = optional({ match_labels = map(string) }) }), [])
 preferred = optional(list({ weight = number, pod_affinity_term = { topology_key = string, namespaces = optional(list(string), []), label_selector = optional({ match_labels = map(string) }) } }), [])
 }
 EOT

 type = object({
 required = optional(list(object({
 topology_key = string
 namespaces = optional(list(string), [])
 label_selector = optional(object({
 match_labels = map(string)
 }))
 })), [])
 preferred = optional(list(object({
 weight = number
 pod_affinity_term = object({
 topology_key = string
 namespaces = optional(list(string), [])
 label_selector = optional(object({
 match_labels = map(string)
 }))
 })
 })), [])
 })

 default = null
}

variable "pod_anti_affinity" {
 description = "spec.template.spec.affinity.pod_anti_affinity — identical shape to pod_affinity (see that variable's description), used to spread Pods apart rather than co-locate them (e.g. one replica per node). Null (the default) omits the block entirely."

 type = object({
 required = optional(list(object({
 topology_key = string
 namespaces = optional(list(string), [])
 label_selector = optional(object({
 match_labels = map(string)
 }))
 })), [])
 preferred = optional(list(object({
 weight = number
 pod_affinity_term = object({
 topology_key = string
 namespaces = optional(list(string), [])
 label_selector = optional(object({
 match_labels = map(string)
 }))
 })
 })), [])
 })

 default = null
}

variable "pod_security_context" {
 description = <<-EOT
 spec.template.spec.security_context — the Pod-LEVEL security context (fs_group and friends).
 Distinct from each container's own `security_context` (see `containers`/`init_containers` above)
 by design — see the file-level comment on why the two are never collapsed into one type. Shape:

 pod_security_context = {
 fs_group = optional(string)
 fs_group_change_policy = optional(string)
 run_as_group = optional(string)
 run_as_non_root = optional(bool, true)
 run_as_user = optional(string)
 supplemental_groups = optional(list(number), [])
 seccomp_profile = optional({ type = optional(string, "RuntimeDefault"), localhost_profile = optional(string) }, {})
 se_linux_options = optional({ level = optional(string), role = optional(string), type = optional(string), user = optional(string) })
 }

 `run_as_non_root` defaults `true` at the Pod level too, mirroring the per-container default in
 this suite's secure-defaults convention — belt-and-suspenders, since the Kubernetes API honors whichever
 of the two (Pod-level or container-level) is more restrictive when both are set. `seccomp_profile.
 type` defaults `"RuntimeDefault"` rather than leaving the seccomp profile unset (unconfined).
 EOT

 type = object({
 fs_group = optional(string)
 fs_group_change_policy = optional(string)
 run_as_group = optional(string)
 run_as_non_root = optional(bool, true)
 run_as_user = optional(string)
 supplemental_groups = optional(list(number), [])
 seccomp_profile = optional(object({
 type = optional(string, "RuntimeDefault")
 localhost_profile = optional(string)
 }), {})
 se_linux_options = optional(object({
 level = optional(string)
 role = optional(string)
 type = optional(string)
 user = optional(string)
 }))
 })

 default = {}
 nullable = false
}

variable "wait_for_rollout" {
 description = "Top-level kubernetes_deployment_v1 argument (not under spec) — when true (the upstream default, kept explicit here), apply blocks until the rollout completes or the provider's internal timeout is hit. See this module's README \"Schema notes that bite\" for the CI-pipeline implication of leaving this true, and set false for CI contexts that want a fast apply backed by a separate external rollout-status check."
 type = bool
 default = true

 nullable = false
}

variable "timeouts" {
 description = <<-EOT
 Optional per-operation timeouts for this resource. `kubernetes_deployment_v1` is one of the
 handful of resources in this provider that does define a `timeouts` block in its own schema
 (confirmed via the schema fallback) — per this suite's convention, this is modeled because this specific
 resource's schema defines it, not assumed universally. None of the three fields carries a
 baked-in default in the live schema (undocumented default), so main.tf renders each sub-block
 only when the caller sets it. Shape:

 timeouts = {
 create = optional(string)
 update = optional(string)
 delete = optional(string)
 }
 EOT

 type = object({
 create = optional(string)
 update = optional(string)
 delete = optional(string)
 })

 default = {}
 nullable = false
}
