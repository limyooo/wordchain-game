"""接口测试：用 TestClient 模拟玩家的完整操作"""
import os

import pytest
from fastapi.testclient import TestClient

import main

# 两个假玩家
HOST = {"X-Player-Id": "host-player-0001"}
STUDENT = {"X-Player-Id": "student-player-0001"}

# 假 AI：上一个词的最后一个字母 → AI 固定回答的词
FAKE_AI_WORDS = {"g": "goat", "r": "rabbit", "e": "eagle", "o": "orange", "t": "tiger"}


@pytest.fixture
def client(tmp_path, monkeypatch):
    """每个测试都用全新的临时文件夹、假 AI、固定的开局词"""
    sessions_dir = tmp_path / "sessions"
    rooms_dir = tmp_path / "rooms"
    os.makedirs(sessions_dir)
    os.makedirs(rooms_dir)
    monkeypatch.setattr(main, "SESSIONS_DIR", str(sessions_dir))
    monkeypatch.setattr(main, "ROOMS_DIR", str(rooms_dir))
    monkeypatch.setattr(main, "ai_next_word", lambda used: FAKE_AI_WORDS.get(used[-1][-1]))
    monkeypatch.setattr(main, "START_WORDS", ["apple"])  # 开局词固定是 apple
    return TestClient(main.app)


def new_game(client, rounds=3, seconds=30, headers=HOST):
    resp = client.post("/api/sessions", json={"rounds": rounds, "seconds": seconds}, headers=headers)
    assert resp.status_code == 200
    return resp.json()


def chat(client, sid, word, headers=HOST):
    resp = client.post(f"/api/sessions/{sid}/chat", json={"message": word}, headers=headers)
    assert resp.status_code == 200
    return resp.json()


# ---------- 单人游戏 ----------
def test_play_and_win(client):
    game = new_game(client, rounds=3)
    assert "apple" in game["messages"][0]["content"]

    r1 = chat(client, game["id"], "egg")     # 第 1 轮，AI 回 goat
    assert r1["rounds"] == 1 and "goat" in r1["reply"]

    r2 = chat(client, game["id"], "tiger")   # 第 2 轮，AI 回 rabbit
    assert r2["rounds"] == 2 and "rabbit" in r2["reply"]

    r3 = chat(client, game["id"], "tomato")  # 第 3 轮，撑够 3 轮 → 赢了
    assert r3["status"] == "won"


def test_wrong_word_does_not_count(client):
    game = new_game(client)
    result = chat(client, game["id"], "dog")  # 首字母不对
    assert result["rounds"] == 0
    assert result["status"] == "playing"
    assert "doesn't start with" in result["reply"]


def test_timeout_loses(client):
    game = new_game(client, seconds=30)
    # 把这一回合的开始时间改到 100 秒前，模拟玩家超时
    data = main.load_session(game["id"])
    data["turn_started_at"] -= 100
    main.save_session(data)

    result = chat(client, game["id"], "egg")
    assert result["status"] == "lost"
    assert "Time's up" in result["reply"]


def test_players_cannot_see_each_others_games(client):
    game = new_game(client, headers=HOST)

    # 学生看不到房主的游戏：列表是空的，直接访问返回 404
    assert client.get("/api/sessions", headers=STUDENT).json() == []
    resp = client.get(f"/api/sessions/{game['id']}/messages", headers=STUDENT)
    assert resp.status_code == 404


def test_missing_player_id_is_rejected(client):
    resp = client.get("/api/sessions")  # 没带 X-Player-Id
    assert resp.status_code == 422


# ---------- 课堂房间 ----------
def create_room(client):
    resp = client.post("/api/rooms", json={"rounds": 3, "seconds": 30}, headers=HOST)
    assert resp.status_code == 200
    return resp.json()["code"]


def join(client, code, nickname, headers):
    resp = client.post(f"/api/rooms/{code}/join", json={"nickname": nickname}, headers=headers)
    return resp


def test_room_flow(client):
    code = create_room(client)
    assert join(client, code, "Teacher", HOST).json()["status"] == "waiting"
    student_game = join(client, code, "Alice", STUDENT).json()

    # 学生不能开始比赛
    assert client.post(f"/api/rooms/{code}/start", headers=STUDENT).status_code == 403

    # 房主开始比赛
    room = client.post(f"/api/rooms/{code}/start", headers=HOST).json()
    assert room["status"] == "playing"

    # 学生的游戏被“懒更新”切换成进行中
    state = client.get(f"/api/sessions/{student_game['id']}/state", headers=STUDENT).json()
    assert state["status"] == "playing"

    # 排行榜上有两个人
    board = client.get(f"/api/rooms/{code}/leaderboard").json()
    assert {row["nickname"] for row in board["rows"]} == {"Teacher", "Alice"}


def test_rejoin_returns_same_game(client):
    code = create_room(client)
    first = join(client, code, "Alice", STUDENT).json()
    second = join(client, code, "Alice", STUDENT).json()
    assert first["id"] == second["id"]  # 每人只能有一局


def test_cannot_join_ended_room(client):
    code = create_room(client)
    client.post(f"/api/rooms/{code}/end", headers=HOST)
    assert join(client, code, "Late", STUDENT).status_code == 409