{
  pkgs,
  python,
  setuptools,
  ...
}:

python.pkgs.buildPythonPackage rec {
  pname = "dbscan1d";
  version = "0.2.4";
  pyproject = true;

  src = pkgs.fetchFromGitHub {
    owner = "d-chambers";
    repo = "dbscan1d";
    rev = "v${version}";
    hash = "sha256-h6FyOI5mHSYBtvXROAv5kDDMrQpeNHslTrPV7hHi0vM=";
  };

  propagatedBuildInputs = with python.pkgs; [
    numpy
    setuptools-scm
  ];

  nativeBuildInputs = [ setuptools ];
}
