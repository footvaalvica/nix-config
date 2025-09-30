{ pkgs, ... }:
let
  python = pkgs.python312;
in
python.pkgs.buildPythonApplication rec {
  pyproject = true;

  pname = "kitchenowl-backend";
  version = "0.7.4";

  src = pkgs.fetchFromGitHub {
    owner = "TomBursch";
    repo = "kitchenowl";
    rev = "v${version}";
    sha256 = "sha256-EyCGSbL4yiS/O31V3GkJYx6n593aPo7Elu9s3reNW1s=";
  };

  preBuild = ''
    cd backend
    echo "[tool.setuptools]" >> pyproject.toml
    echo "py-modules = []" >> pyproject.toml
    echo "" >> pyproject.toml
  '';

  nativeBuildInputs = with pkgs; [
    uv
  ];

  dependencies = with python.pkgs; [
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
    mlxtend
    nltk
    numpy
    oic
    pandas
    pyjwt # Requires version == 2.9.0
    prometheus-flask-exporter
    psycopg2-binary
    recipe-scrapers
    requests
    setuptools
    werkzeug
  ];

  env.UV_PYTHON = python.interpreter;

  buildInputs = [ ];

  postInstall = ''
    python -c "import nltk; nltk.download('averaged_perceptron_tagger_eng', download_dir='.venv/nltk_data')"
    flask db upgrade
  '';
}
