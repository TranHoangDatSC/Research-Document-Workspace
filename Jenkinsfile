/** Run Jenkins
docker run -d `
  --name jenkins-lab `
  --restart unless-stopped `
  -p 8080:8080 -p 50000:50000 `
  -v jenkins_home:/var/jenkins_home `
  -v /var/run/docker.sock:/var/run/docker.sock `
  jenkins/jenkins:lts
*/

/** Init Password
docker exec jenkins-lab cat /var/jenkins_home/secrets/initialAdminPassword
*/

/** Build Jenkins
docker build -f Dockerfile.jenkins -t jenkins-lab:local .
*/

pipeline {
    agent any

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Lint & Unit Tests') {
            steps {
                sh '''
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
                sh 'docker build -t research-doc-workspace:jenkins-ci .'
            }
        }
    }

    post {
        always {
            cleanWs()
        }
    }
}