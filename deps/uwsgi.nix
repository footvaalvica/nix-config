{
  pkgs,
  python,
  setuptools,
  ...
}:

python.pkgs.buildPythonPackage {
  pname = "uwsgi";
  version = "2.0.30";
  pyproject = true;

  src = pkgs.fetchFromGitHub {
    owner = "unbit";
    repo = "uwsgi";
    rev = "6cbb2177ae48af91d2799ff3135abda545cf634c";
    hash = "sha256-NLf5/WHI+MpVD4v37IWT0iv4/1n5J+83jofDS16SeKI=";
  };

  propagatedBuildInputs = [ ];

  nativeBuildInputs = [ setuptools ];
}
