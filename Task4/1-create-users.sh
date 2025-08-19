#!/usr/bin/env bash
set -euo pipefail

FORCE="false"
if [[ "${1:-}" == "--force" ]]; then
  FORCE="true"
fi

# Подготавливаем директорию для хранения конфигурации и сертификатов
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
OUT_DIR="${REPO_ROOT}/Task4/kubeconfigs"
CERTS_DIR="${REPO_ROOT}/Task4/certs"
mkdir -p "${OUT_DIR}" "${CERTS_DIR}"

# Проверяем готовность к запуску скрипта
command -v minikube >/dev/null 2>&1 || { echo "minikube not found" >&2; exit 1; }
command -v kubectl >/dev/null 2>&1 || { echo "kubectl not found" >&2; exit 1; }
command -v openssl >/dev/null 2>&1 || { echo "openssl not found" >&2; exit 1; }

if ! minikube status --profile=minikube | grep -q "host: Running"; then
  echo "Minikube is not running." >&2
  exit 1;
fi

# Подключаем CA-файлы
CA_CRT="${HOME}/.minikube/ca.crt"
CA_KEY="${HOME}/.minikube/ca.key"
if [[ ! -f "${CA_CRT}" || ! -f "${CA_KEY}" ]]; then
  CA_CRT="${HOME}/.minikube/profiles/minikube/client.crt"
  CA_KEY="${HOME}/.minikube/profiles/minikube/client.key"
fi
if [[ ! -f "${CA_CRT}" || ! -f "${CA_KEY}" ]]; then
  echo "Could not find Minikube CA cert/key. Looked in ~/.minikube/." >&2
  exit 1
fi

# Получаем информацию о кластере из текущего контекста миникуба
CLUSTER_NAME="$(kubectl config view -o jsonpath='{.contexts[?(@.name=="minikube")].context.cluster}' 2>/dev/null || true)"
if [[ -z "${CLUSTER_NAME}" ]]; then
  CLUSTER_NAME="$(kubectl config current-context 2>/dev/null || echo minikube)"
fi
SERVER="$(kubectl config view -o jsonpath='{.clusters[?(@.name=="'"${CLUSTER_NAME}"'")].cluster.server}' 2>/dev/null || true)"
if [[ -z "${SERVER}" ]]; then
  SERVER="https://$(minikube ip):8443"
fi
CLUSTER_CA="$(kubectl config view -o jsonpath='{.clusters[?(@.name=="'"${CLUSTER_NAME}"'")].cluster.certificate-authority}' 2>/dev/null || true)"
if [[ -z "${CLUSTER_CA}" ]]; then
  CLUSTER_CA="${HOME}/.minikube/ca.crt"
fi

create_user() {
  local username="$1" group="$2"
  local key="${CERTS_DIR}/${username}.key"
  local csr="${CERTS_DIR}/${username}.csr"
  local crt="${CERTS_DIR}/${username}.crt"
  local kubeconfig="${OUT_DIR}/${username}.kubeconfig"

  if [[ -f "${crt}" && -f "${kubeconfig}" && "${FORCE}" != "true" ]]; then
    echo "User ${username} already exists. Use --force to recreate."
    return 0
  fi

  echo "Generating private key for ${username}..."
  openssl genrsa -out "${key}" 2048 >/dev/null 2>&1

  echo "Generating CSR for ${username} (CN=${username}, O=${group})..."
  openssl req -new -key "${key}" -out "${csr}" -subj "/CN=${username}/O=${group}" >/dev/null 2>&1

  echo "Signing certificate for ${username} with Minikube CA..."
  openssl x509 -req -in "${csr}" -CA "${CA_CRT}" -CAkey "${CA_KEY}" -CAcreateserial -out "${crt}" -days 365 -sha256 >/dev/null 2>&1

  echo "Creating kubeconfig for ${username} at ${kubeconfig}..."
  kubectl config set-cluster "${CLUSTER_NAME}" \
    --kubeconfig="${kubeconfig}" \
    --server="${SERVER}" \
    --certificate-authority="${CLUSTER_CA}" \
    --embed-certs=true >/dev/null

  kubectl config set-credentials "${username}" \
    --kubeconfig="${kubeconfig}" \
    --client-certificate="${crt}" \
    --client-key="${key}" \
    --embed-certs=true >/dev/null

  kubectl config set-context "${username}@${CLUSTER_NAME}" \
    --kubeconfig="${kubeconfig}" \
    --cluster="${CLUSTER_NAME}" \
    --user="${username}" >/dev/null

  kubectl config --kubeconfig="${kubeconfig}" use-context "${username}@${CLUSTER_NAME}" >/dev/null

  echo "Created user ${username} (group: ${group}). Kubeconfig: ${kubeconfig}"
}

# Создаем пользователей
create_user "samoe" "viewers"
create_user "besyachee" "operators"
create_user "zadanie" "privileged"

cat <<EOF
Done.
Kubeconfigs are in: ${OUT_DIR}
Switch to a user context for testing, for example:
  export KUBECONFIG=${OUT_DIR}/username.kubeconfig
  kubectl auth can-i get pods --all-namespaces
EOF
