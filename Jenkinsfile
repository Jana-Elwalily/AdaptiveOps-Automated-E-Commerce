pipeline {
    agent any

    options {
        skipDefaultCheckout(true)
        disableConcurrentBuilds()
        timestamps()
        timeout(time: 30, unit: 'MINUTES')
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
                    test -f k8s/mongodb.yml
                    test -f backend/user-service/Dockerfile
                    test -f backend/product-service/Dockerfile
                    test -f backend/cart-service/Dockerfile
                    test -f backend/order-service/Dockerfile
                    test -f frontend/Dockerfile

                    echo "===== VALIDATING DOCKER COMPOSE ====="

                    docker compose config --quiet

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

                    echo "Application image tag: ${env.IMAGE_TAG}"
                }
            }
        }

        stage('Build Docker Images') {
            steps {
                sh '''
                    set -eu

                    echo "===== BUILDING BACKEND IMAGES ====="

                    for service in user-service product-service cart-service order-service
                    do
                        echo "Building $service"

                        docker build \
                            -t "adaptiveops/$service:$IMAGE_TAG" \
                            "backend/$service"
                    done

                    echo "===== BUILDING FRONTEND IMAGE ====="

                    docker build \
                        --build-arg REACT_APP_USER_SERVICE_URL=/ \
                        --build-arg REACT_APP_PRODUCT_SERVICE_URL=/ \
                        --build-arg REACT_APP_CART_SERVICE_URL=/ \
                        --build-arg REACT_APP_ORDER_SERVICE_URL=/ \
                        -t "adaptiveops/frontend:$IMAGE_TAG" \
                        frontend

                    echo "All application images built successfully"
                '''
            }
        }

        stage('Verify Docker Images') {
            steps {
                sh '''
                    set -eu

                    echo "===== VERIFYING VERSIONED IMAGES ====="

                    for service in user-service product-service cart-service order-service frontend
                    do
                        echo "Verifying adaptiveops/$service:$IMAGE_TAG"

                        docker image inspect \
                            --format '{{.Id}}' \
                            "adaptiveops/$service:$IMAGE_TAG"
                    done

                    echo "All five application images verified"
                '''
            }
        }
    }

    post {
        success {
            echo 'Application build and image verification succeeded.'
        }

        failure {
            echo 'Pipeline failed. Check the failed stage and console output.'
        }

        always {
            echo 'AdaptiveOps pipeline execution finished.'
        }
    }
}
