# Backend de UPSGlam.
#   docker build -t upsglam-backend upsglam_backend
#
# Se ejecuta con infra/docker-compose.yml, que aporta las variables de entorno.

# Etapa 1: compilación con JDK 21 y Maven Wrapper. Nada de esta etapa pasa a la imagen final.
FROM eclipse-temurin:21-jdk-noble AS construccion
WORKDIR /compilacion

# Las dependencias se descargan antes de copiar el código, para que se reutilice la capa
# mientras no cambie el pom.xml.
COPY .mvn .mvn
COPY mvnw pom.xml ./
RUN ./mvnw -q -B dependency:go-offline

# Las pruebas se ejecutan con "./mvnw verify" fuera de la imagen.
COPY src src
RUN ./mvnw -q -B -DskipTests package && \
    cp target/upsglam_backend-*.jar /compilacion/aplicacion.jar

# Etapa 2: solo JRE 21, el JAR y un usuario sin privilegios.
FROM eclipse-temurin:21-jre-noble
RUN useradd --system --no-create-home --shell /usr/sbin/nologin app
WORKDIR /app
COPY --from=construccion --chown=app:app /compilacion/aplicacion.jar aplicacion.jar

USER app
ENV PUERTO=8080
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=40s --retries=3 \
    CMD wget -q -O /dev/null "http://localhost:${PUERTO}/api/salud" || exit 1
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75", "-jar", "aplicacion.jar"]
