# Kubeadm AWS Platform

A hands-on infrastructure automation project demonstrating how to provision AWS infrastructure, prepare Linux hosts, bootstrap a Kubernetes cluster using `kubeadm`, and deploy containerized applications through GitOps with Argo CD and Helm.

The project brings together **Terraform, Ansible, Kubernetes, Helm, Argo CD and GitHub Actions** to build an end-to-end infrastructure and application delivery workflow.

The implementation is being developed incrementally. The initial focus is to build and validate the Linux and Kubernetes host preparation process on a local VMware Ubuntu virtual machine before extending the same automation to AWS EC2.

## Objectives

- Provision AWS infrastructure using Terraform.
- Automate Linux host preparation and Kubernetes prerequisites using Ansible.
- Install and configure containerd as the Kubernetes container runtime.
- Install and configure Kubernetes components: kubeadm, kubelet and kubectl.
- Bootstrap a Kubernetes cluster using kubeadm.
- Deploy and configure a Container Network Interface (CNI).
- Package a Node.js application using Helm.
- Implement GitOps-based application delivery using Argo CD.
- Introduce GitHub Actions to orchestrate infrastructure provisioning, configuration and application delivery.
- Document architecture decisions, implementation details, validation procedures and lessons learned.

## Architecture

The project follows four main implementation layers, with GitHub Actions eventually orchestrating the workflow.

### 1. Infrastructure Provisioning — Terraform

Terraform will provision the underlying AWS infrastructure.

Planned resources:

- VPC and networking components.
- Public and private subnets, as appropriate.
- Internet Gateway and routing.
- Security Groups with restricted access to required ports.
- IAM roles and policies.
- EC2 instances for Kubernetes control-plane and worker nodes.

Infrastructure configuration will be managed as code, with reusable variables and outputs.

The initial AWS target is one control-plane node and two worker nodes. The Terraform configuration will be developed and validated independently before being incorporated into the automated workflow.

### 2. Host Configuration — Ansible

Ansible prepares Linux hosts for Kubernetes installation.

The automation is organised into focused playbooks and reusable roles, with responsibilities separated by configuration stage.

| Playbook | Responsibility |
|---|---|
| `01-host-preparation.yml` | Validate OS, architecture, CPU and memory; install common packages |
| `02-swap.yml` | Check active swap, disable it and persist the configuration |
| `03-kernel.yml` | Load and persist required kernel modules |
| `04-networking.yml` | Configure and apply Kubernetes networking parameters |
| `05-container-runtime.yml` | Install and configure containerd |
| `06-kubernetes-packages.yml` | Install kubeadm, kubelet and kubectl |
| `07-validation.yml` | Validate the resulting node configuration |

The host preparation stages include:

- Operating system and hardware compatibility checks.
- Common package installation.
- Swap disablement and persistence.
- Loading and persisting `overlay` and `br_netfilter`.
- Configuring kernel networking parameters through sysctl.
- Enabling IPv4 forwarding and bridge netfilter.
- Installing and configuring containerd.
- Configuring the containerd systemd cgroup driver.
- Installing and managing Kubernetes package versions.
- Validating the resulting host configuration.

Tasks are designed to be idempotent: running a playbook repeatedly should not introduce unnecessary changes when the host is already in the desired state.

The playbooks are intended to remain independently executable. This will allow future GitHub Actions workflows to orchestrate them in the correct dependency order without embedding the configuration logic in the workflows themselves.

### 3. Kubernetes Bootstrap — kubeadm

The initial cluster bootstrap will be performed manually to reinforce understanding of Kubernetes control-plane initialization and node registration.

Planned activities:

- Initialize the control plane using `kubeadm init`.
- Configure kubectl access.
- Install the selected CNI plugin.
- Join worker nodes using `kubeadm join`.
- Validate node registration and cluster health.
- Inspect control-plane components and the underlying Linux services.

Automating cluster initialization and worker-node joining may be introduced in a later iteration using Ansible.

### 4. Application Delivery — Helm and Argo CD

A simple Node.js application using Express and MongoDB will demonstrate containerization and GitOps-based application delivery.

The planned workflow:

1. Develop and build the Node.js application.
2. Package the application into a container image.
3. Publish the image to Amazon Elastic Container Registry (ECR).
4. Create a Helm chart for the application.
5. Store the chart and deployment configuration in Git.
6. Configure Argo CD to monitor the repository.
7. Deploy and reconcile the application through Argo CD.

Kubernetes resources will include the appropriate Deployments, Services and ingress configuration.

### 5. Workflow Orchestration — GitHub Actions

Once the Terraform and Ansible components are independently implemented and validated, GitHub Actions will orchestrate the infrastructure and configuration lifecycle.

The initial approach will use manually triggered workflows (`workflow_dispatch`) to provide control over when AWS resources are created or destroyed.

The intended workflow will coordinate:

1. AWS authentication.
2. Terraform initialization, validation and infrastructure provisioning.
3. Ansible host configuration.
4. Kubernetes bootstrap activities.
5. Application delivery.

AWS authentication will use GitHub Actions OIDC federation with IAM rather than long-lived AWS access keys stored as repository secrets.

The implementation will also consider:

- Least-privilege IAM permissions.
- Protected environments and approval gates where appropriate.
- Terraform remote state and access controls.
- Clear separation between provisioning, configuration and teardown.
- Explicit safeguards against unintended AWS resource creation and costs.

The objective is to keep infrastructure and configuration logic reusable while using GitHub Actions as the orchestration layer.

## Repository Structure

The repository will evolve as implementation progresses. The intended structure is:

```text
kubeadm-aws-platform/
│
├── README.md
│
├── terraform/
│   ├── providers.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── main.tf
│   ├── networking.tf
│   ├── security-groups.tf
│   ├── iam.tf
│   └── ec2.tf
│
├── ansible/
│   ├── ansible.cfg
│   ├── inventory/
│   │   └── lab.yml
│   ├── group_vars/
│   ├── playbooks/
│   │   ├── 01-host-preparation.yml
│   │   ├── 02-swap.yml
│   │   ├── 03-kernel.yml
│   │   ├── 04-networking.yml
│   │   ├── 05-container-runtime.yml
│   │   ├── 06-kubernetes-packages.yml
│   │   └── 07-validation.yml
│   └── roles/
│       ├── common/
│       ├── swap/
│       ├── kernel/
│       ├── networking/
│       ├── containerd/
│       └── kubernetes/
│
├── kubernetes/
│   ├── bootstrap/
│   ├── networking/
│   └── argocd/
│
└── applications/
    └── nodejs-app/
        ├── src/
        ├── Dockerfile
        └── helm/
            └── nodejs-app/
                ├── Chart.yaml
                ├── values.yaml
                └── templates/
```

This structure is a target layout and will be expanded as the corresponding components are implemented.

## Development Environment

### Local Ansible control environment

Ansible is executed from WSL2 on a Windows 11 development machine.

The current control environment includes:

- WSL2.
- Python 3.12.3.
- Ansible Core 2.21.5.
- Git for version control.

The Ansible repository is stored on the Windows-mounted filesystem and accessed from WSL.

Because Ansible may ignore automatic configuration-file discovery on a world-writable mounted filesystem, the project configuration is explicitly selected when working from the `ansible` directory:

```bash
export ANSIBLE_CONFIG="$PWD/ansible.cfg"
```

This ensures that the project inventory and role paths are used consistently.

### Local managed node

Initial implementation and validation are performed against an Ubuntu Server virtual machine running on VMware Workstation.

The current reference environment:

| Component | Version / Configuration |
|---|---|
| Operating system | Ubuntu Server 26.04.1 LTS |
| Kernel | 7.0.0-48-generic |
| Architecture | x86_64 |
| CPU | 2 vCPUs |
| Memory | Approximately 3.3 GiB |
| Container runtime | containerd 2.2.2 |
| Kubernetes packages | 1.37.4 |
| Container runtime interface tools | crictl 1.37.0 |

The current local lab contains a single control-plane VM. The eventual AWS environment will extend this to a control-plane node and two workers.

The local environment serves as a reference for developing and testing the Ansible automation before applying it to AWS EC2 instances.

## Ansible Configuration and Implementation Decisions

### Inventory and configuration

The project uses a dedicated Ansible configuration file to define the inventory location and role search path.

The configuration also disables SSH host-key checking for the local development lab. This is a convenience for the lab environment; production environments should use appropriate host-key verification.

The inventory keeps host-specific connection details separate from reusable role logic. These include the managed node's address, SSH user, Python interpreter and, where necessary, privilege-escalation executable.

### Privilege escalation on Ubuntu 26.04

During initial Ansible execution, privilege escalation against the Ubuntu 26.04 VM encountered a compatibility issue.

The VM uses `sudo-rs`, which provides the `sudo.ws` executable. Ansible's normal sudo invocation did not work reliably in this environment and resulted in privilege-escalation prompt timeouts.

The workaround was to define the executable specifically for the affected inventory host:

```yaml
ansible_become_exe: /usr/bin/sudo.ws
```

This is intentionally configured per host rather than globally in `ansible.cfg`.

The distinction matters because the workaround is specific to the local Ubuntu VM. Future AWS Ubuntu instances are expected to use the standard sudo executable, so a global override could introduce unnecessary compatibility problems.

Privileged playbooks use Ansible's normal `become: true` mechanism. The `-K` option prompts for the become password at execution time rather than storing it in the repository.

### Idempotency and validation

Idempotency is verified by executing playbooks more than once and inspecting their results.

For example, after the networking configuration was applied successfully, subsequent executions reported no further changes. The same approach was used when validating swap configuration.

The swap role also exposed an important implementation lesson: regular expressions that modify configuration files must distinguish active entries from already-commented entries. The final implementation avoids repeatedly commenting an existing swap entry.

Where practical, the project uses Ansible built-in modules for configuration management. Command execution is reserved for operations where a suitable built-in module is not available or where a direct system command provides the required validation.

## Validation and Operational Commands

The following commands are used during local development and validation.

Run them from the `ansible` directory after selecting the project configuration.

### Inspect inventory and test connectivity

```bash
ansible-inventory --graph

ansible-inventory --host cka-control-plane

ansible k8s_nodes -m ping

ansible k8s_nodes -m ping -b -K
```

The first ping validates Ansible connectivity. The second also tests privilege escalation.

### Syntax-check and execute playbooks

```bash
ansible-playbook --syntax-check playbooks/01-host-preparation.yml

ansible-playbook playbooks/01-host-preparation.yml -K
```

The same process applies to the remaining playbooks.

For example:

```bash
ansible-playbook --syntax-check playbooks/04-networking.yml

ansible-playbook playbooks/04-networking.yml -K
```

### Validate swap configuration

```bash
swapon --show

grep -n swap /etc/fstab
```

The expected result is no active swap devices and no uncommented swap entries in `/etc/fstab`.

### Validate kernel modules

```bash
lsmod | grep -E '^(overlay|br_netfilter)'

cat /etc/modules-load.d/k8s.conf
```

Both required modules should be loaded and present in the persistent module-loading configuration.

### Validate networking parameters

```bash
sysctl net.bridge.bridge-nf-call-iptables

sysctl net.bridge.bridge-nf-call-ip6tables

sysctl net.ipv4.ip_forward
```

All three parameters should report a value of `1`.

The persistent configuration is maintained in:

```text
/etc/sysctl.d/99-kubernetes-cri.conf
```

### Validate services and Kubernetes packages

```bash
systemctl status containerd --no-pager

systemctl status kubelet --no-pager

containerd --version

kubeadm version

kubectl version --client
```

Before `kubeadm init`, the kubelet service may be inactive. This is expected at this stage because kubeadm has not yet generated the node configuration and static pod manifests required for cluster operation.

## Design Principles

- **Infrastructure as Code:** AWS infrastructure will be provisioned and managed through Terraform.
- **Configuration as Code:** Ansible will manage host configuration and package installation.
- **Modularity:** Terraform modules, Ansible roles and focused playbooks will separate responsibilities.
- **Idempotency:** Repeated Ansible executions should converge hosts to the intended configuration.
- **Separation of responsibilities:** Configuration logic belongs in reusable automation; orchestration belongs in GitHub Actions.
- **Version control:** Infrastructure, automation and application deployment configuration will be maintained in Git.
- **Security:** Credentials, private keys, kubeconfigs and other sensitive material will not be committed to the repository.
- **Reproducibility:** Implementation will include deployment, validation and teardown procedures.
- **Incremental delivery:** Changes are implemented, tested and committed as individual milestones.

## Implementation Roadmap

| Phase | Scope | Status |
|---|---|---|
| 1 | Linux host preparation and compatibility checks | Implemented; local validation |
| 2 | Containerd installation and configuration | Implemented; local validation |
| 3 | Kubernetes package installation | Implemented; local validation |
| 4 | Terraform AWS infrastructure provisioning | Planned |
| 5 | Ansible automation against AWS instances | Planned |
| 6 | kubeadm control-plane initialization and worker joining | Planned |
| 7 | CNI installation and cluster validation | Planned |
| 8 | Node.js application, container image and Helm chart | Planned |
| 9 | Argo CD GitOps integration | Planned |
| 10 | GitHub Actions orchestration | Planned |
| 11 | End-to-end documentation and validation | Planned |

## Security and Cost Considerations

- Use IAM roles and least-privilege policies wherever possible.
- Use GitHub OIDC federation for AWS authentication rather than long-lived access keys.
- Restrict SSH and Kubernetes API access to trusted sources.
- Avoid storing credentials, private keys and secrets in Git.
- Use a remote Terraform state backend with appropriate access controls.
- Protect infrastructure-changing workflows with suitable permissions and approval controls.
- Monitor AWS resource usage and costs.
- Destroy lab infrastructure when it is no longer required.

## Project Status

This is an evolving hands-on project accompanying Kubernetes certification preparation and broader DevOps and platform engineering development.

The initial focus is on understanding and implementing the Linux prerequisites for Kubernetes, then building reusable automation around those requirements.

The local VMware environment provides a controlled place to validate each stage before introducing AWS infrastructure. Terraform, GitHub Actions and the application delivery components will be added incrementally as the underlying automation is established.

Implementation details, architecture decisions, validation results and lessons learned will be documented as the project progresses.