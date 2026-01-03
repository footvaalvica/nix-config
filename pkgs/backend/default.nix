# modified from https://cyberchaos.dev/kloenk/nix/-/blob/main/pkgs/kitchenowl/backend.nix
{ pkgs, ... }:
let
  version = "0.7.4";
  src = pkgs.fetchFromGitHub {
    owner = "TomBursch";
    repo = "Kitchenowl";
    rev = "v${version}";
    hash = "sha256-EyCGSbL4yiS/O31V3GkJYx6n593aPo7Elu9s3reNW1s=";
  };

  packageOverrides = final: prev: {
    extruct = prev.extruct.overrideAttrs (oldAttrs: {
      version = "0.17.0";
      src = pkgs.fetchFromGitHub {
        owner = "scrapinghub";
        repo = "extruct";
        rev = "refs/tags/v0.17.0";
        hash = "sha256-CfhIqbhrZkJ232grhHxrmj4H1/Bq33ZXe8kovSOWSK0=";
      };
    });
    flask-basicauth = final.buildPythonPackage {
      pname = "flask-basicauth";
      version = "0.2.0";
      pyproject = true;
      src = pkgs.fetchPypi {
        version = "0.2.0";
        pname = "Flask-BasicAuth";
        hash = "sha256-3169SJ3AkUwiRBnaBZ2ZHrcpiKAc3UuVbVKTLOfVAf8=";
      };
      propagatedBuildInputs = with final; [ flask ];
      nativeBuildInputs = [ final.setuptools ];
      doCheck = false;
    };
    flask-apscheduler = final.buildPythonPackage {
      pname = "Flask-APScheduler";
      version = "1.13.1";
      pyproject = true;
      src = pkgs.fetchPypi {
        version = "1.13.1";
        pname = "Flask-APScheduler";
        hash = "sha256-uSmEbwJvszm3Y2Cw5Px12ni3XG0IYlcVvQ03lJvWB9o=";
      };
      propagatedBuildInputs = with final; [
        flask
        apscheduler
        python-dateutil
      ];
      nativeBuildInputs = [ final.setuptools ];
    };
    sqlite-icu = final.buildPythonPackage {
      pname = "sqlite-icu";
      version = "1.0";
      pyproject = true;
      src = pkgs.fetchPypi {
        pname = "sqlite-icu";
        version = "1.0";
        hash = "sha256-lzyvQfMWcv7XyAUyfB1Ydjb42MvH9uVIbslNaRcDbt0=";
      };
      nativeBuildInputs = [
        pkgs.pkg-config
        final.setuptools
      ];
      buildInputs = with pkgs; [
        icu
        sqlite
      ];
    };
    ingredient-parser-nlp = final.buildPythonPackage {
      pname = "ingredient-parser-nlp";
      version = "1.0.0";
      src = pkgs.fetchFromGitHub {
        owner = "strangetom";
        repo = "ingredient-parser";
        rev = "1.0.0";
        hash = "sha256-xylOF8oQsreZ785pcMgMXja8oR4kJrPaibP4bRbrz8c=";
      };
      nativeBuildInputs = [ final.setuptools ];
      propagatedBuildInputs = with final; [
        nltk
        pint
        python-crfsuite
      ];
      pyproject = true;
    };
    mlextend = final.buildPythonPackage {
      pname = "mlextend";
      version = "0.23.1";
      src = pkgs.fetchFromGitHub {
        owner = "rasbt";
        repo = "mlxtend";
        rev = "v0.23.1";
        hash = "sha256-FlP6UqX/Ejk9c3Enm0EJ0xqy7iOhDlFqjWWxd4VIczQ=";
      };
      nativeBuildInputs = [ final.setuptools ];
      propagatedBuildInputs = with final; [
        scipy
        numpy
        pandas
        scikit-learn
        matplotlib
        joblib
      ];
      pyproject = true;
    };
    dbscan1d = final.buildPythonPackage rec {
      pname = "dbscan1d";
      version = "0.2.4";
      src = pkgs.fetchFromGitHub {
        owner = "d-chambers";
        repo = "dbscan1d";
        rev = "v${version}";
        hash = "sha256-h6FyOI5mHSYBtvXROAv5kDDMrQpeNHslTrPV7hHi0vM=";
      };
      pyproject = true;
      nativeBuildInputs = [ final.setuptools-scm ];
      propagatedBuildInputs = with final; [ numpy ];
    };
    uwsgi = final.buildPythonPackage {
      pname = "uwsgi";
      version = "2.0.30";
      src = pkgs.fetchFromGitHub {
        owner = "unbit";
        repo = "uwsgi";
        rev = "6cbb2177ae48af91d2799ff3135abda545cf634c";
        hash = "sha256-NLf5/WHI+MpVD4v37IWT0iv4/1n5J+83jofDS16SeKI=";
      };
      pyproject = true;
      nativeBuildInputs = [ final.setuptools-scm ];
    };
    uwsgi-tools = final.buildPythonPackage rec {
      pname = "uwsgi-tools";
      version = "1.1.1";
      src = pkgs.fetchFromGitHub {
        owner = "andreif";
        repo = "uwsgi-tools";
        rev = version;
        hash = "sha256-ciok4k6fwijLHw6DKm8Zr5C0bjwEVruh77TWHvloknM=";
      };
      pyproject = true;
      nativeBuildInputs = [ final.setuptools ];
    };
  };

  python3' = pkgs.python312.override { inherit packageOverrides; };
  python3Packages = python3'.pkgs;
in
python3Packages.buildPythonApplication rec {
  pname = "kitchenowl-backend";
  inherit version src;
  postPatch = ''
    cd backend
    rm entrypoint.sh Dockerfile
  '';

  installPhase = ''
    mkdir -p $out/opt/kitchenowl
    cp -r . $out/opt/kitchenowl
  '';

  format = "other";

  propagatedBuildInputs = with python3Packages; [
    apispec
    apispec-webframeworks
    apscheduler
    blurhash-python
    celery
    flask
    flask-jwt-extended
    flask-migrate
    flask-socketio
    flask-sqlalchemy
    flask-bcrypt
    gevent
    ingredient-parser-nlp
    lark
    litellm
    marshmallow
    nltk
    numpy
    oic
    pandas
    prometheus-flask-exporter
    psycopg2-binary
    recipe-scrapers
    requests
    setuptools
    werkzeug

    dbscan1d
    flask-apscheduler
    flask-basicauth
    mlxtend
    sqlite-icu
    uwsgi
    uwsgi-tools
  ];

  passthru = {
    pythonPath = python3Packages.makePythonPath propagatedBuildInputs;
    nltkData = with pkgs.nltk-data; [ averaged-perceptron-tagger ];
    inherit python3Packages;
  };
}
