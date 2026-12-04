"""Validate the scanner fixture export against the official CycloneDX 1.6 schema."""

import hashlib
import json
import subprocess
import sys

from jsonschema import Draft7Validator
from referencing import Registry, Resource


base = "https://cyclonedx.org/schema/"
schemas = {
    "bom-1.6.schema.json": "1ebcb88a2c845ecb6ff7bee7aeabdff9422cb0347f3d6875b241bd444b7e098f",
    "spdx.schema.json": "33863a360fc4d348e183d89c1ca7aa0877f481e7eb55be2d4102a30386188a10",
    "jsf-0.82.schema.json": "2faf5eb3651f2ae5f46091a131770d8d847bbd121139d19c85fc7051bfa58c46",
}

registry = Registry()
for name, checksum in schemas.items():
    content = subprocess.check_output(["curl", "-fsSL", "--max-time", "15", base + name])
    assert hashlib.sha256(content).hexdigest() == checksum, f"Unexpected schema content: {name}"
    resource = Resource.from_contents(json.loads(content))
    registry = registry.with_resource(base + name, resource)
    registry = registry.with_resource("http://cyclonedx.org/schema/" + name, resource)

schema = registry.contents(base + "bom-1.6.schema.json")
Draft7Validator(schema, registry=registry).validate(json.load(sys.stdin))
print("CycloneDX 1.6 schema validation passed.")
