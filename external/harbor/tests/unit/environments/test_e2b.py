import time

import pytest

from harbor.environments.e2b import _SANDBOX_LIFETIME_SEC, E2BEnvironment


class FakeSandbox:
    def __init__(self, failures: int = 0):
        self.failures = failures
        self.timeouts: list[int] = []

    async def set_timeout(self, timeout: int) -> None:
        if self.failures:
            self.failures -= 1
            raise RuntimeError("transient E2B error")
        self.timeouts.append(timeout)


def make_env(sandbox: FakeSandbox) -> E2BEnvironment:
    env = E2BEnvironment.__new__(E2BEnvironment)
    env._sandbox = sandbox
    env._sandbox_deadline = time.monotonic() + _SANDBOX_LIFETIME_SEC
    return env


@pytest.mark.asyncio
async def test_ensure_lifetime_keeps_a_lifetime_that_already_covers_it():
    sandbox = FakeSandbox()
    env = make_env(sandbox)
    deadline = env._sandbox_deadline

    await env.ensure_lifetime(1_200)

    assert sandbox.timeouts == []
    assert env._sandbox_deadline == deadline


@pytest.mark.asyncio
async def test_ensure_lifetime_extends_past_the_creation_lifetime():
    sandbox = FakeSandbox()
    env = make_env(sandbox)

    await env.ensure_lifetime(7_800)

    assert sandbox.timeouts == [7_800]
    assert env._sandbox_deadline > time.monotonic() + _SANDBOX_LIFETIME_SEC


@pytest.mark.asyncio
async def test_ensure_lifetime_retries_a_transient_error():
    sandbox = FakeSandbox(failures=1)
    env = make_env(sandbox)

    await env.ensure_lifetime(7_800)

    assert sandbox.timeouts == [7_800]
    assert env._sandbox_deadline > time.monotonic() + _SANDBOX_LIFETIME_SEC
