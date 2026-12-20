# =========================================================
# Étape 1 : "build" - compile et package l'application avec Gradle (JDK)
# =========================================================
FROM eclipse-temurin:21-jdk AS build

WORKDIR /app

# Fichiers de configuration Gradle d'abord, pour profiter du cache Docker
COPY gradlew settings.gradle build.gradle .openapi-generator-ignore ./
COPY gradle ./gradle

# gradlew peut avoir des fins de ligne Windows (CRLF) : on les convertit en LF
RUN sed -i 's/\r$//' gradlew && chmod +x gradlew

# Téléchargement des dépendances (couche mise en cache tant que build.gradle ne change pas)
RUN ./gradlew --no-daemon dependencies > /dev/null

# Code source puis packaging en WAR exécutable
# (les tests sont lancés à part : ./gradlew test, ou dans la CI)
COPY src ./src
RUN ./gradlew --no-daemon clean bootWar -x test

# =========================================================
# Étape 2 : "runtime" - exécute le WAR avec une simple JRE
# =========================================================
FROM eclipse-temurin:21-jre-alpine

WORKDIR /app

# Utilisateur sans privilèges pour exécuter l'application
RUN addgroup -S spring && adduser -S spring -G spring

COPY --from=build /app/build/libs/*.war app.war

USER spring

EXPOSE 8080

ENTRYPOINT ["java", "-jar", "app.war"]
