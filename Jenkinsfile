pipeline {
    agent any

    options {
        timeout(time: 15, unit: 'MINUTES')
        timestamps()
    }

    environment {
        IMAGE_NAME = 'research-doc-workspace'
        IMAGE_TAG = "jenkins-${env.BUILD_NUMBER}"
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Lint & Unit Tests') {
            steps {
                sh '''
                    set -e
                    python3 -m venv .venv
                    . .venv/bin/activate
                    pip install --upgrade pip
                    pip install -r requirements-dev.txt ruff
                    ruff check app tests
                    python -m pytest
                '''
            }
        }

        stage('Docker Build') {
            steps {
                sh 'docker build -t "${IMAGE_NAME}:${IMAGE_TAG}" .'
            }
        }

        stage('Local Deploy') {
            steps {
                withCredentials([file(credentialsId: 'local-env-file', variable: 'ENV_FILE')]) {
                    sh '''
                        set -e
                        cp "$ENV_FILE" .env
                        docker tag "${IMAGE_NAME}:${IMAGE_TAG}" research-document-workspace:dev
                        docker compose --project-name research-document-workspace up -d --no-build --force-recreate --wait --wait-timeout 180 web worker
                    '''
                }
            }
        }
    }

    post {
        always {
            cleanWs()
        }
    }
}
