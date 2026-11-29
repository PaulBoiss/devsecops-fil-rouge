# Correction du TP 5 · L'image, le SBOM et la signature

Les fichiers corrigés à la fin de cette étape, rangés comme dans le dépôt, corrections des étapes précédentes comprises.

| Fichier | Ce qu'il contient |
| --- | --- |
| `.github/workflows/ci.yml` | workflow durci : déclencheurs, permissions minimales, actions épinglées par SHA, jobs de sécurité |
| `Dockerfile` | image durcie : multi-stage, `slim` épinglée par empreinte, utilisateur non root, `HEALTHCHECK`, gunicorn |
| `app/app.py` | requête paramétrée, `/ping` supprimée, `yaml.safe_load`, secrets lus dans l'environnement |
| `app/requirements.txt` | versions corrigées, épinglées |
| `infra/main.tf` | Terraform corrigé : pas d'identifiants, SSH fermé (SSM), IAM réduit, IMDSv2, chiffrement, secret dans Secrets Manager, bucket privé |
| `k8s/deployment.yaml` | déploiement durci : namespace, Secret, non root, lecture seule, capabilities retirées, seccomp, ressources et sondes ; **mettez votre compte et l'empreinte de votre image à la place de `<compte>` et `<empreinte>`** |
| `.dockerignore` | ce qui n'entre jamais dans l'image (.git, .env, tests, infra, k8s…) |
| `.github/dependabot.yml` | Dependabot pour pip, les actions et l'image de base |
| `.gitignore` | `.env` et `gitleaks.json` |
| `.gitleaksignore` | les quatre détections de l'historique, secrets révoqués |
| `.pre-commit-config.yaml` | bonus du TP 1 : le hook gitleaks avant chaque commit |

Hadolint ne remonte plus rien ; l'image v2 est plus petite et a moins de vulnérabilités ; le job `image` publie sur GHCR une image signée par son empreinte. Le workflow ne contient aucun compte en dur : il publie sous le vôtre.

Pour comparer avec votre fichier, puis le reprendre au besoin (commitez votre travail avant) :

```bash
git diff --no-index .github/workflows/ci.yml corrections/tp5-image/.github/workflows/ci.yml
cp corrections/tp5-image/.github/workflows/ci.yml .github/workflows/ci.yml
```

Ce dossier n'est jamais exécuté ni analysé : les workflows ne tournent que depuis `.github/workflows/` à la racine, et les commandes des TP visent `app/`, `infra/` et `k8s/`.
