output "id" {
 description = "Terraform-assigned resource id for this Deployment (namespace/name). primary_output."
 value = kubernetes_deployment_v1.this.id
}

output "uid" {
 description = "Kubernetes API server UID for this Deployment. Survives a Terraform-side replace, unlike `id`; useful for cross-referencing with kubectl or audit logs."
 value = kubernetes_deployment_v1.this.metadata[0].uid
}

output "name" {
 description = "metadata.name of this Deployment. Consumed by terraform-kubernetes-service (selector target reference) and terraform-kubernetes-horizontal-pod-autoscaler (scale_target_ref.name)."
 value = kubernetes_deployment_v1.this.metadata[0].name
}

output "namespace" {
 description = "metadata.namespace this Deployment applies to — the same value passed in as var.metadata.namespace, typically terraform-kubernetes-namespace's `name` output."
 value = kubernetes_deployment_v1.this.metadata[0].namespace
}

output "labels" {
 description = "The rendered metadata.labels map as applied to the Deployment object itself (not the Pod template — see pod_template_labels)."
 value = kubernetes_deployment_v1.this.metadata[0].labels
}

output "annotations" {
 description = "The rendered metadata.annotations map as applied to the Deployment object itself."
 value = kubernetes_deployment_v1.this.metadata[0].annotations
}

output "pod_template_labels" {
 description = "The rendered selector/Pod-template labels map (merge(var.selector_labels, var.pod_template_labels)) — the same value applied to spec.selector.match_labels and spec.template.metadata.labels. Consumed by terraform-kubernetes-service, whose own selector must match a subset of this map to route traffic to this Deployment's Pods."
 value = merge(var.selector_labels, var.pod_template_labels)
}

output "selector_labels" {
 description = "The exact spec.selector.match_labels map rendered on this Deployment — a strict subset of pod_template_labels by construction (see var.selector_labels)."
 value = kubernetes_deployment_v1.this.spec[0].selector[0].match_labels
}

output "replicas" {
 description = "The rendered spec.replicas value (as a string — see var.replicas's description for why the live schema types this field as String). Note this drifts from var.replicas once an HPA targets this Deployment; see README Troubleshooting."
 value = kubernetes_deployment_v1.this.spec[0].replicas
}
