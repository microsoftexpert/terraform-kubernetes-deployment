# terraform-kubernetes-deployment — main.tf
#
# kubernetes_deployment_v1.this is the sole keystone resource for this composite module.
#
# Rendering conventions used throughout this file (see variables.tf's file-level comment for the
# full for_each-pattern rationale sibling composites mirror):
# - `dynamic` blocks gate on `!= null` only for object-typed fields whose variable-level default is
# genuinely `null` (a field the caller must opt into). Object-typed fields whose default is `{}`
# (e.g. container security_context, its capabilities/seccomp_profile children, pod_security_context)
# always resolve to a real, non-null object, so those are rendered as plain static nested blocks
# — adding a `dynamic` gate on an always-true condition would be dead ceremony, not "genuinely
# optional" per this suite's "try(x, null) only where genuinely optional" convention.
# - `container` and `init_container` render via two independently-written `dynamic` blocks with
# identical internal structure. Terraform has no mechanism to share a block body between two
# different block types, so this duplication is expected, not a copy-paste oversight — the two
# upstream schema blocks (`spec.template.spec.container` / `.init_container`) are themselves
# schema-identical, confirmed via the schema fallback.
# - `resources.requests` / `resources.limits` are rendered by dropping any null-valued key rather
# than sending an explicit null through to the API — Kubernetes' resource quantity map has no
# concept of an explicitly-absent-but-present key, and the Kubernetes provider represents both
# `requests`/`limits` as flat `map(string)` attributes here, not further nested blocks.

resource "kubernetes_deployment_v1" "this" {
 metadata {
 name = var.metadata.name
 namespace = var.metadata.namespace
 labels = var.metadata.labels
 annotations = var.metadata.annotations
 }

 wait_for_rollout = var.wait_for_rollout

 spec {
 replicas = tostring(var.replicas) # force-cast: spec.replicas is typed String upstream to distinguish explicit 0 from unset

 min_ready_seconds = var.min_ready_seconds
 paused = var.paused
 progress_deadline_seconds = var.progress_deadline_seconds
 revision_history_limit = var.revision_history_limit

 # immutable after creation (apply-time "field is immutable" risk, not a plan-time ForceNew flag
 # — confirmed against the live schema and documented in SCOPE.md "Provider gotchas").
 selector {
 match_labels = var.selector_labels
 }

 strategy {
 type = var.strategy.type

 # Only meaningful under RollingUpdate — Recreate tears down every old Pod before creating new
 # ones, so the live schema's rolling_update sub-block has no effect there.
 dynamic "rolling_update" {
 for_each = var.strategy.type == "RollingUpdate" ? [var.strategy.rolling_update]: []
 content {
 max_surge = rolling_update.value.max_surge
 max_unavailable = rolling_update.value.max_unavailable
 }
 }
 }

 template {
 metadata {
 # selector_labels is always a subset of the template's labels by construction — see
 # var.selector_labels's description for why this merge is unconditional, never overridable.
 labels = merge(var.selector_labels, var.pod_template_labels)
 annotations = var.pod_template_annotations
 }

 spec {
 # --- pinned, not exposed as variables (per this suite's secure-defaults convention) ---
 host_network = false
 host_pid = false
 host_ipc = false

 # Deployments only support "Always" — any other value is rejected by the Kubernetes API at
 # apply time (see variables.tf's file-level "deliberately out of scope" comment).
 restart_policy = "Always"

 # automount_service_account_token is set explicitly (default false) rather than left unset —
 # this module's own plan sanity check proved that an absent value does NOT fall through to
 # the referenced ServiceAccount's own setting; the provider injects `true` regardless. See
 # variables.tf's automount_service_account_token description for the full writeup.
 automount_service_account_token = var.automount_service_account_token
 service_account_name = var.service_account_name

 dns_policy = var.dns_policy
 node_selector = var.node_selector
 termination_grace_period_seconds = var.termination_grace_period_seconds
 priority_class_name = var.priority_class_name
 scheduler_name = var.scheduler_name
 runtime_class_name = var.runtime_class_name
 hostname = var.hostname
 subdomain = var.subdomain
 enable_service_links = var.enable_service_links
 share_process_namespace = var.share_process_namespace

 dynamic "image_pull_secrets" {
 for_each = var.image_pull_secrets
 content {
 name = image_pull_secrets.value
 }
 }

 dynamic "dns_config" {
 for_each = var.dns_config != null ? [var.dns_config]: []
 content {
 nameservers = dns_config.value.nameservers
 searches = dns_config.value.searches

 dynamic "option" {
 for_each = dns_config.value.options
 content {
 name = option.key
 value = option.value
 }
 }
 }
 }

 dynamic "host_aliases" {
 for_each = var.host_aliases
 content {
 ip = host_aliases.key
 hostnames = host_aliases.value.hostnames
 }
 }

 dynamic "readiness_gate" {
 for_each = var.readiness_gates
 content {
 condition_type = readiness_gate.value
 }
 }

 dynamic "toleration" {
 for_each = var.tolerations
 content {
 key = toleration.value.key
 operator = toleration.value.operator
 value = toleration.value.value
 effect = toleration.value.effect
 toleration_seconds = toleration.value.toleration_seconds != null ? tostring(toleration.value.toleration_seconds): null
 }
 }

 dynamic "topology_spread_constraint" {
 for_each = var.topology_spread_constraints
 content {
 max_skew = topology_spread_constraint.value.max_skew
 topology_key = topology_spread_constraint.value.topology_key
 when_unsatisfiable = topology_spread_constraint.value.when_unsatisfiable
 min_domains = topology_spread_constraint.value.min_domains
 node_affinity_policy = topology_spread_constraint.value.node_affinity_policy
 node_taints_policy = topology_spread_constraint.value.node_taints_policy

 dynamic "label_selector" {
 for_each = length(topology_spread_constraint.value.match_label_selector) > 0 ? [topology_spread_constraint.value.match_label_selector]: []
 content {
 match_labels = label_selector.value
 }
 }
 }
 }

 dynamic "affinity" {
 for_each = (var.node_affinity != null || var.pod_affinity != null || var.pod_anti_affinity != null) ? [1]: []
 content {
 dynamic "node_affinity" {
 for_each = var.node_affinity != null ? [var.node_affinity]: []
 content {
 dynamic "required_during_scheduling_ignored_during_execution" {
 for_each = node_affinity.value.required != null ? [node_affinity.value.required]: []
 content {
 dynamic "node_selector_term" {
 for_each = required_during_scheduling_ignored_during_execution.value.node_selector_terms
 content {
 dynamic "match_expressions" {
 for_each = node_selector_term.value.match_expressions
 content {
 key = match_expressions.value.key
 operator = match_expressions.value.operator
 values = match_expressions.value.values
 }
 }
 }
 }
 }
 }

 dynamic "preferred_during_scheduling_ignored_during_execution" {
 for_each = node_affinity.value.preferred
 content {
 weight = preferred_during_scheduling_ignored_during_execution.value.weight
 preference {
 dynamic "match_expressions" {
 for_each = preferred_during_scheduling_ignored_during_execution.value.preference.match_expressions
 content {
 key = match_expressions.value.key
 operator = match_expressions.value.operator
 values = match_expressions.value.values
 }
 }
 }
 }
 }
 }
 }

 dynamic "pod_affinity" {
 for_each = var.pod_affinity != null ? [var.pod_affinity]: []
 content {
 dynamic "required_during_scheduling_ignored_during_execution" {
 for_each = pod_affinity.value.required
 content {
 topology_key = required_during_scheduling_ignored_during_execution.value.topology_key
 namespaces = required_during_scheduling_ignored_during_execution.value.namespaces

 dynamic "label_selector" {
 for_each = required_during_scheduling_ignored_during_execution.value.label_selector != null ? [required_during_scheduling_ignored_during_execution.value.label_selector]: []
 content {
 match_labels = label_selector.value.match_labels
 }
 }
 }
 }

 dynamic "preferred_during_scheduling_ignored_during_execution" {
 for_each = pod_affinity.value.preferred
 content {
 weight = preferred_during_scheduling_ignored_during_execution.value.weight
 pod_affinity_term {
 topology_key = preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.topology_key
 namespaces = preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.namespaces

 dynamic "label_selector" {
 for_each = preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.label_selector != null ? [preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.label_selector]: []
 content {
 match_labels = label_selector.value.match_labels
 }
 }
 }
 }
 }
 }
 }

 dynamic "pod_anti_affinity" {
 for_each = var.pod_anti_affinity != null ? [var.pod_anti_affinity]: []
 content {
 dynamic "required_during_scheduling_ignored_during_execution" {
 for_each = pod_anti_affinity.value.required
 content {
 topology_key = required_during_scheduling_ignored_during_execution.value.topology_key
 namespaces = required_during_scheduling_ignored_during_execution.value.namespaces

 dynamic "label_selector" {
 for_each = required_during_scheduling_ignored_during_execution.value.label_selector != null ? [required_during_scheduling_ignored_during_execution.value.label_selector]: []
 content {
 match_labels = label_selector.value.match_labels
 }
 }
 }
 }

 dynamic "preferred_during_scheduling_ignored_during_execution" {
 for_each = pod_anti_affinity.value.preferred
 content {
 weight = preferred_during_scheduling_ignored_during_execution.value.weight
 pod_affinity_term {
 topology_key = preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.topology_key
 namespaces = preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.namespaces

 dynamic "label_selector" {
 for_each = preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.label_selector != null ? [preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.label_selector]: []
 content {
 match_labels = label_selector.value.match_labels
 }
 }
 }
 }
 }
 }
 }
 }
 }

 # Pod-level security_context — always rendered: var.pod_security_context's own default ({})
 # resolves to a real object (run_as_non_root defaults true), never null. Distinct from each
 # container's own security_context below — see variables.tf's file-level comment.
 security_context {
 fs_group = var.pod_security_context.fs_group
 fs_group_change_policy = var.pod_security_context.fs_group_change_policy
 run_as_group = var.pod_security_context.run_as_group
 run_as_non_root = var.pod_security_context.run_as_non_root
 run_as_user = var.pod_security_context.run_as_user
 supplemental_groups = var.pod_security_context.supplemental_groups

 # seccomp_profile's own default ({}) also always resolves non-null — static, not dynamic.
 seccomp_profile {
 type = var.pod_security_context.seccomp_profile.type
 localhost_profile = var.pod_security_context.seccomp_profile.localhost_profile
 }

 # se_linux_options carries no default -> genuinely null unless the caller sets it.
 dynamic "se_linux_options" {
 for_each = var.pod_security_context.se_linux_options != null ? [var.pod_security_context.se_linux_options]: []
 content {
 level = se_linux_options.value.level
 role = se_linux_options.value.role
 type = se_linux_options.value.type
 user = se_linux_options.value.user
 }
 }
 }

 # -----------------------------------------------------------------------------------------
 # containers — for_each map keyed by container name (the map key IS the name; never
 # duplicated as an attribute). THIS is the pattern block sibling composites mirror verbatim.
 # -----------------------------------------------------------------------------------------
 dynamic "container" {
 for_each = var.containers
 content {
 name = container.key
 image = container.value.image
 command = container.value.command
 args = container.value.args
 working_dir = container.value.working_dir
 image_pull_policy = container.value.image_pull_policy
 tty = container.value.tty
 stdin = container.value.stdin
 stdin_once = container.value.stdin_once
 termination_message_path = container.value.termination_message_path
 termination_message_policy = container.value.termination_message_policy
 restart_policy = container.value.restart_policy

 # REQUIRED per this suite's convention — no dynamic gate; every container must render this block.
 # Keys with a null value are dropped rather than sent to the API as an explicit null,
 # since resources.requests/limits are flat map(string) attributes, not nested blocks.
 resources {
 requests = { for k, v in {
 cpu = container.value.resources.requests.cpu
 memory = container.value.resources.requests.memory
 "ephemeral-storage" = container.value.resources.requests.ephemeral_storage
 }: k => v if v != null }

 limits = { for k, v in {
 cpu = container.value.resources.limits.cpu
 memory = container.value.resources.limits.memory
 "ephemeral-storage" = container.value.resources.limits.ephemeral_storage
 }: k => v if v != null }
 }

 # security_context's own default ({}) always resolves non-null — static, not dynamic.
 # Secure-by-default trio per this suite's convention: run_as_non_root/read_only_root_filesystem true,
 # allow_privilege_escalation/privileged false, capabilities.drop = ["ALL"].
 security_context {
 run_as_non_root = container.value.security_context.run_as_non_root
 allow_privilege_escalation = container.value.security_context.allow_privilege_escalation
 read_only_root_filesystem = container.value.security_context.read_only_root_filesystem
 privileged = container.value.security_context.privileged
 run_as_user = container.value.security_context.run_as_user
 run_as_group = container.value.security_context.run_as_group

 # capabilities' own default ({drop=["ALL"]}) always resolves non-null — static.
 capabilities {
 add = container.value.security_context.capabilities.add
 drop = container.value.security_context.capabilities.drop
 }

 # seccomp_profile's own default ({}) always resolves non-null — static.
 seccomp_profile {
 type = container.value.security_context.seccomp_profile.type
 localhost_profile = container.value.security_context.seccomp_profile.localhost_profile
 }

 # se_linux_options carries no default -> genuinely null unless the caller sets it.
 dynamic "se_linux_options" {
 for_each = container.value.security_context.se_linux_options != null ? [container.value.security_context.se_linux_options]: []
 content {
 level = se_linux_options.value.level
 role = se_linux_options.value.role
 type = se_linux_options.value.type
 user = se_linux_options.value.user
 }
 }
 }

 # env — for_each map keyed by env var name.
 dynamic "env" {
 for_each = container.value.env
 content {
 name = env.key
 value = env.value.value

 dynamic "value_from" {
 for_each = env.value.value_from != null ? [env.value.value_from]: []
 content {
 dynamic "config_map_key_ref" {
 for_each = value_from.value.config_map_key_ref != null ? [value_from.value.config_map_key_ref]: []
 content {
 name = config_map_key_ref.value.name
 key = config_map_key_ref.value.key
 optional = config_map_key_ref.value.optional
 }
 }

 dynamic "secret_key_ref" {
 for_each = value_from.value.secret_key_ref != null ? [value_from.value.secret_key_ref]: []
 content {
 name = secret_key_ref.value.name
 key = secret_key_ref.value.key
 optional = secret_key_ref.value.optional
 }
 }

 dynamic "field_ref" {
 for_each = value_from.value.field_ref != null ? [value_from.value.field_ref]: []
 content {
 field_path = field_ref.value.field_path
 api_version = field_ref.value.api_version
 }
 }

 dynamic "resource_field_ref" {
 for_each = value_from.value.resource_field_ref != null ? [value_from.value.resource_field_ref]: []
 content {
 resource = resource_field_ref.value.resource
 container_name = resource_field_ref.value.container_name
 divisor = resource_field_ref.value.divisor
 }
 }
 }
 }
 }
 }

 # env_from — order-sensitive per the live schema's own documented precedence behavior;
 # deliberately stays a list, not remodeled into a map. See variables.tf's file comment.
 dynamic "env_from" {
 for_each = container.value.env_from
 content {
 prefix = env_from.value.prefix

 dynamic "config_map_ref" {
 for_each = env_from.value.config_map_ref != null ? [env_from.value.config_map_ref]: []
 content {
 name = config_map_ref.value.name
 optional = config_map_ref.value.optional
 }
 }

 dynamic "secret_ref" {
 for_each = env_from.value.secret_ref != null ? [env_from.value.secret_ref]: []
 content {
 name = secret_ref.value.name
 optional = secret_ref.value.optional
 }
 }
 }
 }

 # ports — for_each map keyed by logical port name; the map key IS the port's `name`.
 dynamic "port" {
 for_each = container.value.ports
 content {
 name = port.key
 container_port = port.value.container_port
 protocol = port.value.protocol
 host_port = port.value.host_port
 host_ip = port.value.host_ip
 }
 }

 # volume_mounts — for_each map keyed by mount_path (the API's real per-container
 # uniqueness key — NOT the volume name, since one volume can legally be mounted twice at
 # two different paths with different sub_paths).
 dynamic "volume_mount" {
 for_each = container.value.volume_mounts
 content {
 name = volume_mount.value.name
 mount_path = volume_mount.key
 sub_path = volume_mount.value.sub_path
 sub_path_expr = volume_mount.value.sub_path_expr
 read_only = volume_mount.value.read_only
 mount_propagation = volume_mount.value.mount_propagation
 }
 }

 # volume_devices — for_each map keyed by device_path, same reasoning as volume_mounts.
 dynamic "volume_device" {
 for_each = container.value.volume_devices
 content {
 name = volume_device.value.name
 device_path = volume_device.key
 }
 }

 dynamic "liveness_probe" {
 for_each = container.value.liveness_probe != null ? [container.value.liveness_probe]: []
 content {
 initial_delay_seconds = liveness_probe.value.initial_delay_seconds
 period_seconds = liveness_probe.value.period_seconds
 timeout_seconds = liveness_probe.value.timeout_seconds
 success_threshold = liveness_probe.value.success_threshold
 failure_threshold = liveness_probe.value.failure_threshold

 dynamic "exec" {
 for_each = liveness_probe.value.exec != null ? [liveness_probe.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = liveness_probe.value.http_get != null ? [liveness_probe.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = liveness_probe.value.tcp_socket != null ? [liveness_probe.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }

 dynamic "grpc" {
 for_each = liveness_probe.value.grpc != null ? [liveness_probe.value.grpc]: []
 content {
 port = grpc.value.port
 service = grpc.value.service
 }
 }
 }
 }

 dynamic "readiness_probe" {
 for_each = container.value.readiness_probe != null ? [container.value.readiness_probe]: []
 content {
 initial_delay_seconds = readiness_probe.value.initial_delay_seconds
 period_seconds = readiness_probe.value.period_seconds
 timeout_seconds = readiness_probe.value.timeout_seconds
 success_threshold = readiness_probe.value.success_threshold
 failure_threshold = readiness_probe.value.failure_threshold

 dynamic "exec" {
 for_each = readiness_probe.value.exec != null ? [readiness_probe.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = readiness_probe.value.http_get != null ? [readiness_probe.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = readiness_probe.value.tcp_socket != null ? [readiness_probe.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }

 dynamic "grpc" {
 for_each = readiness_probe.value.grpc != null ? [readiness_probe.value.grpc]: []
 content {
 port = grpc.value.port
 service = grpc.value.service
 }
 }
 }
 }

 dynamic "startup_probe" {
 for_each = container.value.startup_probe != null ? [container.value.startup_probe]: []
 content {
 initial_delay_seconds = startup_probe.value.initial_delay_seconds
 period_seconds = startup_probe.value.period_seconds
 timeout_seconds = startup_probe.value.timeout_seconds
 success_threshold = startup_probe.value.success_threshold
 failure_threshold = startup_probe.value.failure_threshold

 dynamic "exec" {
 for_each = startup_probe.value.exec != null ? [startup_probe.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = startup_probe.value.http_get != null ? [startup_probe.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = startup_probe.value.tcp_socket != null ? [startup_probe.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }

 dynamic "grpc" {
 for_each = startup_probe.value.grpc != null ? [startup_probe.value.grpc]: []
 content {
 port = grpc.value.port
 service = grpc.value.service
 }
 }
 }
 }

 dynamic "lifecycle" {
 for_each = container.value.lifecycle != null ? [container.value.lifecycle]: []
 content {
 dynamic "post_start" {
 for_each = lifecycle.value.post_start != null ? [lifecycle.value.post_start]: []
 content {
 dynamic "exec" {
 for_each = post_start.value.exec != null ? [post_start.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = post_start.value.http_get != null ? [post_start.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = post_start.value.tcp_socket != null ? [post_start.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }
 }
 }

 dynamic "pre_stop" {
 for_each = lifecycle.value.pre_stop != null ? [lifecycle.value.pre_stop]: []
 content {
 dynamic "exec" {
 for_each = pre_stop.value.exec != null ? [pre_stop.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = pre_stop.value.http_get != null ? [pre_stop.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = pre_stop.value.tcp_socket != null ? [pre_stop.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }
 }
 }
 }
 }
 }
 }

 # -----------------------------------------------------------------------------------------
 # init_containers — identical shape/content to containers above (the upstream schema mirrors
 # container 1:1 for init_container). Duplicated, not shared, per this file's header comment.
 # -----------------------------------------------------------------------------------------
 dynamic "init_container" {
 for_each = var.init_containers
 content {
 name = init_container.key
 image = init_container.value.image
 command = init_container.value.command
 args = init_container.value.args
 working_dir = init_container.value.working_dir
 image_pull_policy = init_container.value.image_pull_policy
 tty = init_container.value.tty
 stdin = init_container.value.stdin
 stdin_once = init_container.value.stdin_once
 termination_message_path = init_container.value.termination_message_path
 termination_message_policy = init_container.value.termination_message_policy
 restart_policy = init_container.value.restart_policy

 resources {
 requests = { for k, v in {
 cpu = init_container.value.resources.requests.cpu
 memory = init_container.value.resources.requests.memory
 "ephemeral-storage" = init_container.value.resources.requests.ephemeral_storage
 }: k => v if v != null }

 limits = { for k, v in {
 cpu = init_container.value.resources.limits.cpu
 memory = init_container.value.resources.limits.memory
 "ephemeral-storage" = init_container.value.resources.limits.ephemeral_storage
 }: k => v if v != null }
 }

 security_context {
 run_as_non_root = init_container.value.security_context.run_as_non_root
 allow_privilege_escalation = init_container.value.security_context.allow_privilege_escalation
 read_only_root_filesystem = init_container.value.security_context.read_only_root_filesystem
 privileged = init_container.value.security_context.privileged
 run_as_user = init_container.value.security_context.run_as_user
 run_as_group = init_container.value.security_context.run_as_group

 capabilities {
 add = init_container.value.security_context.capabilities.add
 drop = init_container.value.security_context.capabilities.drop
 }

 seccomp_profile {
 type = init_container.value.security_context.seccomp_profile.type
 localhost_profile = init_container.value.security_context.seccomp_profile.localhost_profile
 }

 dynamic "se_linux_options" {
 for_each = init_container.value.security_context.se_linux_options != null ? [init_container.value.security_context.se_linux_options]: []
 content {
 level = se_linux_options.value.level
 role = se_linux_options.value.role
 type = se_linux_options.value.type
 user = se_linux_options.value.user
 }
 }
 }

 dynamic "env" {
 for_each = init_container.value.env
 content {
 name = env.key
 value = env.value.value

 dynamic "value_from" {
 for_each = env.value.value_from != null ? [env.value.value_from]: []
 content {
 dynamic "config_map_key_ref" {
 for_each = value_from.value.config_map_key_ref != null ? [value_from.value.config_map_key_ref]: []
 content {
 name = config_map_key_ref.value.name
 key = config_map_key_ref.value.key
 optional = config_map_key_ref.value.optional
 }
 }

 dynamic "secret_key_ref" {
 for_each = value_from.value.secret_key_ref != null ? [value_from.value.secret_key_ref]: []
 content {
 name = secret_key_ref.value.name
 key = secret_key_ref.value.key
 optional = secret_key_ref.value.optional
 }
 }

 dynamic "field_ref" {
 for_each = value_from.value.field_ref != null ? [value_from.value.field_ref]: []
 content {
 field_path = field_ref.value.field_path
 api_version = field_ref.value.api_version
 }
 }

 dynamic "resource_field_ref" {
 for_each = value_from.value.resource_field_ref != null ? [value_from.value.resource_field_ref]: []
 content {
 resource = resource_field_ref.value.resource
 container_name = resource_field_ref.value.container_name
 divisor = resource_field_ref.value.divisor
 }
 }
 }
 }
 }
 }

 dynamic "env_from" {
 for_each = init_container.value.env_from
 content {
 prefix = env_from.value.prefix

 dynamic "config_map_ref" {
 for_each = env_from.value.config_map_ref != null ? [env_from.value.config_map_ref]: []
 content {
 name = config_map_ref.value.name
 optional = config_map_ref.value.optional
 }
 }

 dynamic "secret_ref" {
 for_each = env_from.value.secret_ref != null ? [env_from.value.secret_ref]: []
 content {
 name = secret_ref.value.name
 optional = secret_ref.value.optional
 }
 }
 }
 }

 dynamic "port" {
 for_each = init_container.value.ports
 content {
 name = port.key
 container_port = port.value.container_port
 protocol = port.value.protocol
 host_port = port.value.host_port
 host_ip = port.value.host_ip
 }
 }

 dynamic "volume_mount" {
 for_each = init_container.value.volume_mounts
 content {
 name = volume_mount.value.name
 mount_path = volume_mount.key
 sub_path = volume_mount.value.sub_path
 sub_path_expr = volume_mount.value.sub_path_expr
 read_only = volume_mount.value.read_only
 mount_propagation = volume_mount.value.mount_propagation
 }
 }

 dynamic "volume_device" {
 for_each = init_container.value.volume_devices
 content {
 name = volume_device.value.name
 device_path = volume_device.key
 }
 }

 dynamic "liveness_probe" {
 for_each = init_container.value.liveness_probe != null ? [init_container.value.liveness_probe]: []
 content {
 initial_delay_seconds = liveness_probe.value.initial_delay_seconds
 period_seconds = liveness_probe.value.period_seconds
 timeout_seconds = liveness_probe.value.timeout_seconds
 success_threshold = liveness_probe.value.success_threshold
 failure_threshold = liveness_probe.value.failure_threshold

 dynamic "exec" {
 for_each = liveness_probe.value.exec != null ? [liveness_probe.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = liveness_probe.value.http_get != null ? [liveness_probe.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = liveness_probe.value.tcp_socket != null ? [liveness_probe.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }

 dynamic "grpc" {
 for_each = liveness_probe.value.grpc != null ? [liveness_probe.value.grpc]: []
 content {
 port = grpc.value.port
 service = grpc.value.service
 }
 }
 }
 }

 dynamic "readiness_probe" {
 for_each = init_container.value.readiness_probe != null ? [init_container.value.readiness_probe]: []
 content {
 initial_delay_seconds = readiness_probe.value.initial_delay_seconds
 period_seconds = readiness_probe.value.period_seconds
 timeout_seconds = readiness_probe.value.timeout_seconds
 success_threshold = readiness_probe.value.success_threshold
 failure_threshold = readiness_probe.value.failure_threshold

 dynamic "exec" {
 for_each = readiness_probe.value.exec != null ? [readiness_probe.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = readiness_probe.value.http_get != null ? [readiness_probe.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = readiness_probe.value.tcp_socket != null ? [readiness_probe.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }

 dynamic "grpc" {
 for_each = readiness_probe.value.grpc != null ? [readiness_probe.value.grpc]: []
 content {
 port = grpc.value.port
 service = grpc.value.service
 }
 }
 }
 }

 dynamic "startup_probe" {
 for_each = init_container.value.startup_probe != null ? [init_container.value.startup_probe]: []
 content {
 initial_delay_seconds = startup_probe.value.initial_delay_seconds
 period_seconds = startup_probe.value.period_seconds
 timeout_seconds = startup_probe.value.timeout_seconds
 success_threshold = startup_probe.value.success_threshold
 failure_threshold = startup_probe.value.failure_threshold

 dynamic "exec" {
 for_each = startup_probe.value.exec != null ? [startup_probe.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = startup_probe.value.http_get != null ? [startup_probe.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = startup_probe.value.tcp_socket != null ? [startup_probe.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }

 dynamic "grpc" {
 for_each = startup_probe.value.grpc != null ? [startup_probe.value.grpc]: []
 content {
 port = grpc.value.port
 service = grpc.value.service
 }
 }
 }
 }

 dynamic "lifecycle" {
 for_each = init_container.value.lifecycle != null ? [init_container.value.lifecycle]: []
 content {
 dynamic "post_start" {
 for_each = lifecycle.value.post_start != null ? [lifecycle.value.post_start]: []
 content {
 dynamic "exec" {
 for_each = post_start.value.exec != null ? [post_start.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = post_start.value.http_get != null ? [post_start.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = post_start.value.tcp_socket != null ? [post_start.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }
 }
 }

 dynamic "pre_stop" {
 for_each = lifecycle.value.pre_stop != null ? [lifecycle.value.pre_stop]: []
 content {
 dynamic "exec" {
 for_each = pre_stop.value.exec != null ? [pre_stop.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = pre_stop.value.http_get != null ? [pre_stop.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = pre_stop.value.tcp_socket != null ? [pre_stop.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }
 }
 }
 }
 }
 }
 }

 # -----------------------------------------------------------------------------------------
 # volumes — for_each map keyed by volume name (the map key IS the name).
 # -----------------------------------------------------------------------------------------
 dynamic "volume" {
 for_each = var.volumes
 content {
 name = volume.key

 dynamic "config_map" {
 for_each = volume.value.config_map != null ? [volume.value.config_map]: []
 content {
 name = config_map.value.name
 optional = config_map.value.optional
 default_mode = config_map.value.default_mode

 dynamic "items" {
 for_each = config_map.value.items
 content {
 key = items.key
 path = coalesce(items.value.path, items.key)
 mode = items.value.mode
 }
 }
 }
 }

 dynamic "secret" {
 for_each = volume.value.secret != null ? [volume.value.secret]: []
 content {
 secret_name = secret.value.secret_name
 optional = secret.value.optional
 default_mode = secret.value.default_mode

 dynamic "items" {
 for_each = secret.value.items
 content {
 key = items.key
 path = coalesce(items.value.path, items.key)
 mode = items.value.mode
 }
 }
 }
 }

 dynamic "empty_dir" {
 for_each = volume.value.empty_dir != null ? [volume.value.empty_dir]: []
 content {
 medium = empty_dir.value.medium
 size_limit = empty_dir.value.size_limit
 }
 }

 dynamic "persistent_volume_claim" {
 for_each = volume.value.persistent_volume_claim != null ? [volume.value.persistent_volume_claim]: []
 content {
 claim_name = persistent_volume_claim.value.claim_name
 read_only = persistent_volume_claim.value.read_only
 }
 }

 dynamic "host_path" {
 for_each = volume.value.host_path != null ? [volume.value.host_path]: []
 content {
 path = host_path.value.path
 type = host_path.value.type
 }
 }
 }
 }
 }
 }
 }

 # var.timeouts always resolves to a real object (default {}); create/update/delete individually
 # fall through to null when unset, which the provider treats as "no override" per that field's own
 # undocumented-default handling — always rendered, matching this module's other always-present
 # blocks whose backing variable defaults to {} rather than null.
 timeouts {
 create = var.timeouts.create
 update = var.timeouts.update
 delete = var.timeouts.delete
 }
}
