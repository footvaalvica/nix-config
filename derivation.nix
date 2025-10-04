{
  pkgs,
  python,

  dbscan1d,
  flaskApScheduler,
  flaskBasicauth,
  mlxtend,
  pyjwt,
  sqliteIcu,
  uwsgi,
  uwsgiTools,
  ...
}:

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

  dependencies =
    (with python.pkgs; [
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
    ])
    # Locally packaged
    ++ [
      dbscan1d
      flaskApScheduler
      flaskBasicauth
      mlxtend
      # pyjwt # TODO override python packages
      # sqliteIcu
      uwsgi
      uwsgiTools
    ];

  env.UV_PYTHON = python.interpreter;

  buildInputs = [ ];

  postInstall = ''
    python -c "import nltk; nltk.download('averaged_perceptron_tagger_eng', download_dir='.venv/nltk_data')"
    flask db upgrade
  '';
}
