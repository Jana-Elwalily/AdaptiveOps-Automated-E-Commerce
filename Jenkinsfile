pipeline {
    agent any

    options {
        skipDefaultCheckout(true)
        disableConcurrentBuilds()
        timestamps()
        timeout(time: 40, unit: 'MINUTES')
    }

    triggers {
        pollSCM('H/2 * * * *')
    }

    parameters {
        booleanParam(
            name: 'SIMULATE_CANDIDATE_FAILURE',
            defaultValue: false,
            description: 'Stop the isolated product container to demonstrate candidate rejection'
        )
        booleanParam(
            name: 'SIMULATE_POST_DEPLOY_FAILURE',
            defaultValue: false,
            description: 'Demonstrate automatic rollback after deployment'
        )
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Validate Configuration') {
            steps {
                sh '''
                    set -eu

                    echo "===== VALIDATING PROJECT FILES ====="

                    test -f docker-compose.yml
                    test -f docker-compose.ci.yml
                    test -f ci/nginx.conf
                    test -f ci/smoke_test.py
                    test -f seed.sh
                    test -f smokeTest/smokeTest.py
                    test -f ci/deploy.sh
                    test -f ci/check_metrics.py
                    test -f k8s/mongodb.yml
                    test -f k8s/ci/jenkins-rbac.yml
                    test -f backend/user-service/Dockerfile
                    test -f backend/product-service/Dockerfile
                    test -f backend/cart-service/Dockerfile
                    test -f backend/order-service/Dockerfile
                    test -f frontend/Dockerfile

                    docker compose config --quiet
                    bash -n ci/build-images.sh
                    bash -n ci/test-candidate.sh
                    bash -n ci/deploy.sh
                    PYTHONPATH=ci python3 -m unittest discover -s ci -p test_check_metrics.py
                    bash -n seed.sh
                    command -v curl
                    command -v jq
                    python3 -c "import requests; print('Requests version:', requests.__version__)"

                    python3 --version
                    kind version

                    identity=$(kubectl --context kind-adaptiveops auth whoami -o json \
                        | jq -er '.status.userInfo.username')
                    test "$identity" = system:serviceaccount:default:adaptiveops-jenkins

                    echo "Configuration validation passed"
                '''
            }
        }

        stage('Prepare Version') {
            steps {
                script {
                    def commit = sh(
                        script: 'git rev-parse --short=12 HEAD',
                        returnStdout: true
                    ).trim()

                    env.IMAGE_TAG = "build-${env.BUILD_NUMBER}-${commit}"
                    env.CI_PROJECT = "adaptiveops-ci-${env.BUILD_NUMBER}"

                    echo "Application image tag: ${env.IMAGE_TAG}"
                    echo "CI project name: ${env.CI_PROJECT}"
                }
            }
        }

        stage('Build Docker Images') {
            steps {
                sh 'bash ci/build-images.sh'
            }
        }

        stage('Verify Docker Images') {
            steps {
                sh '''
                    set -eu

                    for service in user-service product-service cart-service order-service frontend
                    do
                        docker image inspect \
                            --format '{{.Id}}' \
                            "adaptiveops/$service:$IMAGE_TAG"
                    done

                    echo "All five application images verified"
                '''
            }
        }

        stage('Test Candidate Images') {
            steps {
                withEnv(["SIMULATE_CANDIDATE_FAILURE=${params.SIMULATE_CANDIDATE_FAILURE == true}"]) {
                    sh 'bash ci/test-candidate.sh'
                }
            }
        }

        stage('Load Images into Kubernetes') {
            steps {
                sh '''
                    set -eu

                    for service in user-service product-service cart-service order-service frontend
                    do
                        kind load docker-image \
                            "adaptiveops/$service:$IMAGE_TAG" \
                            --name adaptiveops
                    done

                    echo "All five images loaded into Kubernetes"
                '''
            }
        }

        stage('Verify Kubernetes Images') {
            steps {
                sh '''
                    set -eu
                    set +x

                    NODE_IMAGES=$(docker exec \
                        adaptiveops-control-plane crictl images)

                    for service in user-service product-service cart-service order-service frontend
                    do
                        echo "$NODE_IMAGES" | awk \
                            -v image="docker.io/adaptiveops/$service" \
                            -v tag="$IMAGE_TAG" \
                            '
                            $1 == image && $2 == tag {
                                found = 1
                            }

                            END {
                                if (!found) {
                                    exit 1
                                }
                            }
                            '

                        echo "[PASS] $service available inside kind"
                    done

                    echo "All five Kubernetes images verified"
                '''
            }
        }

        stage('Deploy and Verify') {
            steps {
                withEnv([
                    "SIMULATE_POST_DEPLOY_FAILURE=${params.SIMULATE_POST_DEPLOY_FAILURE == true}"
                ]) {
                    sh 'bash ci/deploy.sh'
                }
            }

            post {
                always {
                    archiveArtifacts(
                        artifacts: 'release-state/*',
                        allowEmptyArchive: true
                    )
                }
            }
        }
    }

    post {
        success {
            echo 'AdaptiveOps CI/CD completed successfully.'
        }

        failure {
            echo 'Pipeline failed. Review testing, deployment and rollback logs.'
        }

        always {
            echo 'AdaptiveOps pipeline execution finished.'
        }
    }
}
