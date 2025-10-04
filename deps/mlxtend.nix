{
  pkgs,
  python,
  setuptools,
  ...
}:

python.pkgs.buildPythonPackage rec {
  pname = "mlxtend";
  version = "0.23.1";
  pyproject = true;

  src = pkgs.fetchFromGitHub {
    owner = "rasbt";
    repo = "mlxtend";
    rev = "v${version}";
    sha256 = "sha256-FlP6UqX/Ejk9c3Enm0EJ0xqy7iOhDlFqjWWxd4VIczQ=";
  };

  propagatedBuildInputs = with python.pkgs; [
    scipy
    numpy
    pandas
    scikit-learn
    matplotlib
    joblib
  ];

  nativeBuildInputs = [ setuptools ];
}
