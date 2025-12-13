{
  pkgs,
  python,
  setuptools,
  ...
}:

python.pkgs.buildPythonPackage rec {
  pname = "uwsgi-tools";
  version = "1.1.1";
  pyproject = true;

  src = pkgs.fetchFromGitHub {
    owner = "andreif";
    repo = "uwsgi-tools";
    rev = version;
    hash = "sha256-ciok4k6fwijLHw6DKm8Zr5C0bjwEVruh77TWHvloknM=";
  };

  propagatedBuildInputs = [ ];

  nativeBuildInputs = [ setuptools ];
}
