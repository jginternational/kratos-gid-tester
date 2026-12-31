

setlocal EnableDelayedExpansion

rem do not echo every command
@echo off

set version="10.4.3"

echo "Deploying kratos-tester:%version%"

git tag -f %version%
git push --tags --force
docker build --no-cache -t kratos-tester:latest -t kratos-tester:%version% .

if %errorlevel% neq 0 (
    echo Error: Docker build failed.
    exit /b %errorlevel%
)

docker tag kratos-tester:%version% fjgarate/kratos-tester:%version%
docker push fjgarate/kratos-tester:%version%
docker tag kratos-tester:latest fjgarate/kratos-tester:latest
docker push fjgarate/kratos-tester:latest
