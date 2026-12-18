"""Rebuild nullable.h5ad from the tiny MEX fixture with h5py and NumPy."""
from pathlib import Path

import h5py
import numpy as np

ROOT = Path(__file__).resolve().parent
MEX = ROOT / "tiny counts"
TEXT = h5py.string_dtype("utf-8")


def encoded(node, kind, version="0.1.0"):
    node.attrs.update({"encoding-type": kind, "encoding-version": version})
    return node


def labels(group, name, values):
    node = encoded(group.create_group(name), "nullable-string-array")
    encoded(node.create_dataset("values", data=values, dtype=TEXT), "string-array", "0.2.0")
    encoded(node.create_dataset("mask", data=np.zeros(len(values), dtype=bool)), "array", "0.2.0")


def axis(file, name, ids, columns):
    node = encoded(file.create_group(name), "dataframe", "0.2.0")
    node.attrs["_index"] = "_index"
    node.attrs.create("column-order", columns, dtype=TEXT)
    labels(node, "_index", ids)
    return node


def create():
    barcodes = (MEX / "barcodes.tsv").read_text().splitlines()
    features = [r.split("\t") for r in (MEX / "features.tsv").read_text().splitlines()]
    # MEX entries are grouped by cell, so each column becomes a CSR row in AnnData.
    dims, *entries = [tuple(map(int, r.split())) for r in (MEX / "matrix.mtx").read_text().splitlines()
                      if not r.startswith("%")]
    assert dims == (len(features), len(barcodes), len(entries))
    genes, cells, counts = np.array(entries, dtype="i4").T
    assert np.all(cells[1:] >= cells[:-1])
    with h5py.File(ROOT / "nullable.h5ad", "w") as file:
        encoded(file, "anndata")
        x = encoded(file.create_group("X"), "csr_matrix")
        x.attrs["shape"] = (len(barcodes), len(features))
        x["data"] = counts
        x["indices"] = genes - 1
        x["indptr"] = np.bincount(cells, minlength=len(barcodes) + 1).cumsum()
        # Generic X has no expression-scale metadata. Identify the MEX counts explicitly.
        layers = encoded(file.create_group("layers"), "dict")
        layers["counts"] = x
        axis(file, "obs", barcodes, [])
        var = axis(file, "var", [row[0] for row in features], ["gene_name"])
        names = encoded(var.create_group("gene_name"), "categorical", "0.2.0")
        names.attrs["ordered"] = False
        # Reverse the dictionary so a reader that ignores category codes fails QC.
        labels(names, "categories", [row[1] for row in reversed(features)])
        encoded(names.create_dataset("codes", data=np.arange(len(features) - 1, -1, -1, dtype="i4")),
                "array", "0.2.0")


if __name__ == "__main__":
    create()
