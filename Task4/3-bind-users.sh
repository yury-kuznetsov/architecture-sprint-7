#!/usr/bin/env bash
set -euo pipefail

# viewers -> cluster-readonly
kubectl apply -f - <<'EOF'
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: viewers-view
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: view
subjects:
  - kind: Group
    name: viewers
    apiGroup: rbac.authorization.k8s.io
EOF

# operators -> cluster-config
kubectl apply -f - <<'EOF'
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: operators-cluster-config
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: cluster-config
subjects:
  - kind: Group
    name: operators
    apiGroup: rbac.authorization.k8s.io
EOF

# privileged -> cluster-secrets
kubectl apply -f - <<'EOF'
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: privileged-secrets-read
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: cluster-secrets
subjects:
  - kind: Group
    name: privileged
    apiGroup: rbac.authorization.k8s.io
EOF

echo "Done."