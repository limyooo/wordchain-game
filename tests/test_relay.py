"""接力模式的测试：轮流接词、答错淘汰、超时淘汰、迟到加入、隐私"""
import os

import pytest
from fastapi.testclient import TestClient

import main

HOST = {"X-Player-Id": "host-player-0001"}
ALICE = {"X-Player-Id": "alice-player-0001"}
BOB = {"X-Player-Id": "bob-player-0001"}


@pytest.fixture
def client(tmp_path, monkeypatch):
    """每个测试都用全新的临时文件夹，开局词固定是 apple"""
    sessions_dir = tmp_path / "sessions"
    rooms_dir = tmp_path / "rooms"
    os.makedirs(sessions_dir)
    os.makedirs(rooms_dir)
    monkeypatch.setattr(main, "SESSIONS_DIR", str(sessions_dir))
    monkeypatch.setattr(main, "ROOMS_DIR", str(rooms_dir))
    monkeypatch.setattr(main, "START_WORDS", ["apple"])
    return TestClient(main.app)


def create_relay_room(client, seconds=20):
    resp = client.post("/api/rooms", json={"mode": "relay", "seconds": seconds}, headers=HOST)
    assert resp.status_code == 200
    room = resp.json()
    assert room["mode"] == "relay"
    return room["code"]


def join(client, code, nickname, headers):
    return client.post(f"/api/rooms/{code}/relay/join", json={"nickname": nickname}, headers=headers)


def state(client, code, headers):
    resp = client.get(f"/api/rooms/{code}/relay", headers=headers)
    assert resp.status_code == 200
    return resp.json()


def play(client, code, word, headers):
    return client.post(f"/api/rooms/{code}/relay/word", json={"word": word}, headers=headers)


def start(client, code):
    return client.post(f"/api/rooms/{code}/start", headers=HOST)


def test_needs_two_players_to_start(client):
    code = create_relay_room(client)
    join(client, code, "Teacher", HOST)
    assert start(client, code).status_code == 409


def test_players_take_turns(client):
    code = create_relay_room(client)
    join(client, code, "Teacher", HOST)
    join(client, code, "Alice", ALICE)
    assert start(client, code).status_code == 200

    s = state(client, code, HOST)
    assert s["chain"][0]["word"] == "apple"
    assert s["current_nickname"] == "Teacher" and s["is_my_turn"]

    # 还没轮到 Alice
    assert play(client, code, "egg", ALICE).status_code == 409

    # Teacher 接对了，轮到 Alice
    result = play(client, code, "egg", HOST).json()
    assert result["ok"]
    assert result["state"]["current_nickname"] == "Alice"
    assert [c["word"] for c in result["state"]["chain"]] == ["apple", "egg"]


def test_wrong_word_eliminates_and_last_player_wins(client):
    code = create_relay_room(client)
    join(client, code, "Teacher", HOST)
    join(client, code, "Alice", ALICE)
    start(client, code)

    play(client, code, "egg", HOST)
    result = play(client, code, "dog", ALICE).json()  # 首字母不对 → 淘汰
    assert not result["ok"]
    assert result["state"]["status"] == "finished"
    assert result["state"]["winner"] == "Teacher"

    ranks = {p["nickname"]: p["rank"] for p in result["state"]["players"]}
    assert ranks == {"Teacher": 1, "Alice": 2}


def test_timeout_eliminates_current_player(client):
    code = create_relay_room(client, seconds=20)
    join(client, code, "Teacher", HOST)
    join(client, code, "Alice", ALICE)
    start(client, code)

    # 把 Teacher 这一回合的截止时间改到 100 秒前，模拟他一直没回答
    room = main.load_room(code)
    room["relay"]["turn_deadline"] -= 100
    main.save_room(room)

    s = state(client, code, ALICE)  # Alice 刷新页面时，服务器发现 Teacher 超时了
    assert s["status"] == "finished"
    assert s["winner"] == "Alice"
    teacher = next(p for p in s["players"] if p["nickname"] == "Teacher")
    assert teacher["out_reason"] == "Time's up"


def test_late_player_joins_end_of_queue(client):
    code = create_relay_room(client)
    join(client, code, "Teacher", HOST)
    join(client, code, "Alice", ALICE)
    start(client, code)

    s = join(client, code, "Bob", BOB).json()
    assert [p["nickname"] for p in s["players"]] == ["Teacher", "Alice", "Bob"]
    assert s["players"][2]["late"]


def test_empty_word_is_not_a_mistake(client):
    code = create_relay_room(client)
    join(client, code, "Teacher", HOST)
    join(client, code, "Alice", ALICE)
    start(client, code)

    assert play(client, code, "   ", HOST).status_code == 422
    assert state(client, code, HOST)["i_am_alive"]


def test_state_does_not_leak_player_ids(client):
    code = create_relay_room(client)
    join(client, code, "Teacher", HOST)
    join(client, code, "Alice", ALICE)

    text = client.get(f"/api/rooms/{code}/relay", headers=ALICE).text
    assert "host-player-0001" not in text
    assert "alice-player-0001" not in text


def test_cannot_join_after_game_ends(client):
    code = create_relay_room(client)
    join(client, code, "Teacher", HOST)
    join(client, code, "Alice", ALICE)
    start(client, code)
    client.post(f"/api/rooms/{code}/end", headers=HOST)

    assert join(client, code, "Bob", BOB).status_code == 409


def test_version_conflict_is_rejected(client):
    code = create_relay_room(client)
    join(client, code, "Teacher", HOST)

    room = main.load_room(code)
    old_version = room["version"]
    # 第一次带着旧版本号保存：成功，版本号加 1
    assert main.save_room(room, expected_version=old_version)
    # 第二次还拿旧版本号保存：被拒绝（模拟有人抢先改过了）
    stale = main.load_room(code)
    assert not main.save_room(stale, expected_version=old_version)