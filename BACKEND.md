# Backend Requirements: PostgreSQL + pgvector for Face Recognition

## Overview
Backend specification for migrating from Hive-based local storage to PostgreSQL with pgvector extension for efficient face recognition. Implemented in Rust.

## Database Schema

### Table: `faces`

```sql
CREATE TABLE faces (
    id SERIAL PRIMARY KEY,
    name VARCHAR(255) NOT NULL UNIQUE,
    embedding vector(128) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    image_path VARCHAR(512),

    CONSTRAINT valid_name CHECK (char_length(name) > 0),
    CONSTRAINT valid_path CHECK (image_path IS NULL OR char_length(image_path) > 0)
);
```

### Indexes

```sql
-- Create HNSW index for fast approximate nearest neighbor search
CREATE INDEX faces_embedding_hnsw_idx
ON faces
USING hnsw (embedding vector_cosine_ops)
WITH (
    m = 16,              -- Max connections per node (default: 16)
    ef_construction = 64 -- Index building ef (default: 64)
);

-- Index for name-based queries
CREATE INDEX faces_name_idx ON faces(name);

-- Index for created_at queries
CREATE INDEX faces_created_at_idx ON faces(created_at DESC);
```

### pgvector Configuration

```sql
-- Enable pgvector extension
CREATE EXTENSION IF NOT EXISTS vector;

-- Set recommended settings for cosine similarity
-- These can be tuned based on dataset size
SET ivfflat.probes = 1;  -- For exact search during testing
-- SET ivfflat.probes = 10; -- For approximate search in production (adjust based on recall/accuracy needs)

-- Verify installation
SELECT * FROM pg_extension WHERE extname = 'vector';
```

## API Endpoints

### Authentication
All endpoints require API key in header: `X-API-Key: <your_key>`

### 1. Register Face
**POST** `/api/v1/faces`

**Request Body:**
```json
{
  "name": "John Doe",
  "embedding": [0.123, -0.456, ..., 0.789],  // 128 floats
  "image_path": "/path/to/face_image.jpg"  // optional
}
```

**Response:** `201 Created`
```json
{
  "id": 1,
  "name": "John Doe",
  "embedding": [0.123, -0.456, ..., 0.789],
  "created_at": "2026-01-18T10:30:00Z",
  "image_path": "/path/to/face_image.jpg"
}
```

**Error:** `409 Conflict` if name already exists

---

### 2. Recognize Face (Similarity Search)
**POST** `/api/v1/faces/recognize`

**Request Body:**
```json
{
  "embedding": [0.123, -0.456, ..., 0.789],  // 128 floats
  "threshold": 0.5,  // Optional: cosine similarity threshold (default: 0.5)
  "limit": 5  // Optional: max results (default: 5)
}
```

**Response:** `200 OK`
```json
{
  "matches": [
    {
      "id": 1,
      "name": "John Doe",
      "similarity": 0.92,
      "image_path": "/path/to/face_image.jpg"
    }
  ],
  "best_match": {
    "id": 1,
    "name": "John Doe",
    "similarity": 0.92,
    "image_path": "/path/to/face_image.jpg"
  }
}
```

**Query:**
```sql
SELECT
    id, name, image_path,
    1 - (embedding <=> $1::vector) as similarity
FROM faces
WHERE 1 - (embedding <=> $1::vector) >= $2
ORDER BY embedding <=> $1::vector
LIMIT $3;
```

---

### 3. Get Face by Name
**GET** `/api/v1/faces/{name}`

**Response:** `200 OK`
```json
{
  "id": 1,
  "name": "John Doe",
  "embedding": [0.123, -0.456, ..., 0.789],
  "created_at": "2026-01-18T10:30:00Z",
  "image_path": "/path/to/face_image.jpg"
}
```

**Error:** `404 Not Found`

---

### 4. List All Faces
**GET** `/api/v1/faces`

**Query Params:**
- `page` (default: 1)
- `limit` (default: 50, max: 100)
- `sort_by` (default: created_at, options: name, created_at)
- `order` (default: desc, options: asc, desc)

**Response:** `200 OK`
```json
{
  "faces": [
    {
      "id": 1,
      "name": "John Doe",
      "created_at": "2026-01-18T10:30:00Z",
      "image_path": "/path/to/face_image.jpg"
    }
  ],
  "pagination": {
    "page": 1,
    "limit": 50,
    "total": 100,
    "total_pages": 2
  }
}
```

**Query:**
```sql
SELECT id, name, created_at, image_path
FROM faces
ORDER BY {sort_by} {order}
LIMIT $1 OFFSET $2;
```

---

### 5. Update Face
**PUT** `/api/v1/faces/{name}`

**Request Body:**
```json
{
  "embedding": [0.123, -0.456, ..., 0.789],  // optional
  "image_path": "/new/path/to/image.jpg"  // optional
}
```

**Response:** `200 OK`
```json
{
  "id": 1,
  "name": "John Doe",
  "embedding": [0.123, -0.456, ..., 0.789],
  "created_at": "2026-01-18T10:30:00Z",
  "image_path": "/new/path/to/image.jpg"
}
```

---

### 6. Delete Face
**DELETE** `/api/v1/faces/{name}`

**Response:** `204 No Content`

**Error:** `404 Not Found`

---

### 7. Batch Import
**POST** `/api/v1/faces/batch`

**Request Body:**
```json
{
  "faces": [
    {
      "name": "John Doe",
      "embedding": [0.123, -0.456, ..., 0.789],
      "image_path": "/path/to/image1.jpg"
    },
    {
      "name": "Jane Smith",
      "embedding": [0.321, -0.654, ..., 0.987],
      "image_path": "/path/to/image2.jpg"
    }
  ]
}
```

**Response:** `201 Created`
```json
{
  "imported": 2,
  "failed": 0,
  "errors": []
}
```

---

### 8. Health Check
**GET** `/health`

**Response:** `200 OK`
```json
{
  "status": "healthy",
  "database": "connected",
  "pgvector": "enabled",
  "version": "1.0.0"
}
```

---

## Rust Implementation Requirements

### Dependencies (Cargo.toml)

```toml
[dependencies]
# Async runtime
tokio = { version = "1.35", features = ["full"] }

# Web framework
axum = "0.7"
tower = "0.4"
tower-http = { version = "0.5", features = ["cors", "trace"] }

# Database
sqlx = { version = "0.7", features = ["runtime-tokio-rustls", "postgres", "uuid", "chrono", "migrate"] }
deadpool-postgres = "0.12"

# Serialization
serde = { version = "1.0", features = ["derive"] }
serde_json = "1.0"

# Authentication
jsonwebtoken = "9.2"

# Error handling
anyhow = "1.0"
thiserror = "1.0"

# Configuration
config = "0.14"

# Logging
tracing = "0.1"
tracing-subscriber = { version = "0.3", features = ["env-filter"] }

# Validation
validator = { version = "0.18", features = ["derive"] }
```

### Database Connection Pool

```rust
use deadpool_postgres::{Config, Pool, Runtime};

pub async fn create_pool(database_url: &str) -> Result<Pool, anyhow::Error> {
    let cfg = Config::from_str(database_url)?;
    let pool = cfg.create_pool(Some(Runtime::Tokio1), NoTls)?;

    // Verify pgvector extension
    let mut client = pool.get().await?;
    client.execute("CREATE EXTENSION IF NOT EXISTS vector", &[]).await?;

    Ok(pool)
}
```

### Face Data Model

```rust
use serde::{Deserialize, Serialize};
use sqlx::FromRow;
use chrono::{DateTime, Utc};
use validator::Validate;

#[derive(Debug, Serialize, Deserialize, FromRow)]
pub struct Face {
    pub id: i32,
    pub name: String,
    pub embedding: Vec<f32>,  // 128 f32 values
    pub created_at: DateTime<Utc>,
    pub image_path: Option<String>,
}

#[derive(Debug, Deserialize, Validate)]
pub struct CreateFaceRequest {
    #[validate(length(min = 1, max = 255))]
    pub name: String,
    #[validate(length(min = 128, max = 128))]
    pub embedding: Vec<f32>,
    pub image_path: Option<String>,
}

#[derive(Debug, Deserialize, Validate)]
pub struct RecognizeRequest {
    #[validate(length(min = 128, max = 128))]
    pub embedding: Vec<f32>,
    #[validate(range(min = 0.0, max = 1.0))]
    #[serde(default = "default_threshold")]
    pub threshold: f64,
    #[validate(range(min = 1, max = 100))]
    #[serde(default = "default_limit")]
    pub limit: i64,
}

fn default_threshold() -> f64 { 0.5 }
fn default_limit() -> i64 { 5 }
```

### Similarity Search Query

```rust
pub async fn find_similar_faces(
    pool: &Pool,
    embedding: Vec<f32>,
    threshold: f64,
    limit: i64,
) -> Result<Vec<FaceWithSimilarity>, sqlx::Error> {
    let query = r#"
        SELECT
            id, name, embedding, created_at, image_path,
            1 - (embedding <=> $1::vector) as similarity
        FROM faces
        WHERE 1 - (embedding <=> $1::vector) >= $2
        ORDER BY embedding <=> $1::vector
        LIMIT $3
    "#;

    sqlx::query_as::<_, FaceWithSimilarity>(query)
        .bind(embedding)
        .bind(threshold)
        .bind(limit)
        .fetch_all(pool)
        .await
}

#[derive(Debug, Serialize, FromRow)]
pub struct FaceWithSimilarity {
    pub id: i32,
    pub name: String,
    pub embedding: Vec<f32>,
    pub created_at: DateTime<Utc>,
    pub image_path: Option<String>,
    pub similarity: f64,
}
```

---

## Migration Strategy: Hive → PostgreSQL

### Step 1: Export Data from Hive
```dart
// In Flutter app
import 'package:hive_flutter/hive_flutter.dart';
import 'dart:convert';

Future<void> exportHiveData() async {
  final box = await Hive.openBox<FaceData>('face_data');
  final data = box.values.map((face) => face.toJson()).toList();

  final jsonString = jsonEncode(data);
  await File('hive_export.json').writeAsString(jsonString);
}
```

### Step 2: Import to PostgreSQL
```rust
use std::fs;
use serde_json;

pub async fn import_from_hive(
    pool: &Pool,
    json_file: &str,
) -> Result<ImportStats, anyhow::Error> {
    let content = fs::read_to_string(json_file)?;
    let faces_data: Vec<serde_json::Value> = serde_json::from_str(&content)?;

    let mut imported = 0;
    let mut failed = 0;

    for face in faces_data {
        let name = face["name"].as_str().ok_or("Missing name")?;
        let embedding: Vec<f32> = face["embedding"]
            .as_array()
            .ok_or("Missing embedding")?
            .iter()
            .map(|v| v.as_f64().unwrap_or(0.0) as f32)
            .collect();

        let created_at = face["createdAt"].as_str().unwrap_or(&Utc::now().to_rfc3339());
        let image_path = face["imagePath"].as_str().map(String::from);

        let result = sqlx::query(
            "INSERT INTO faces (name, embedding, created_at, image_path)
             VALUES ($1, $2, $3, $4)
             ON CONFLICT (name) DO NOTHING"
        )
        .bind(name)
        .bind(embedding)
        .bind(created_at)
        .bind(image_path)
        .execute(pool)
        .await;

        match result {
            Ok(_) => imported += 1,
            Err(_) => failed += 1,
        }
    }

    Ok(ImportStats { imported, failed })
}
```

---

## Performance Considerations

### HNSW Index Tuning
- **Small dataset (< 10K)**: `m = 16, ef_construction = 64`
- **Medium dataset (10K-100K)**: `m = 32, ef_construction = 128`
- **Large dataset (> 100K)**: `m = 64, ef_construction = 256`

### Query Optimization
```sql
-- Set probes higher for better recall (slower)
SET hnsw.ef_search = 100;

-- Set probes lower for faster queries (less accurate)
SET hnsw.ef_search = 10;
```

### Connection Pool Size
```rust
// Recommended for moderate load
let pool_config = PoolConfig::new(max_size = 10, min_idle = 2);
```

---

## Security Requirements

### API Key Management
1. Store API keys in environment variables
2. Implement rate limiting (e.g., 100 requests/minute per key)
3. Rotate keys regularly
4. Log all API access

### Database Security
1. Use connection with minimum required permissions
2. Enable SSL/TLS for database connections
3. Regular backups
4. Enable row-level security if multi-tenant

### Input Validation
1. Validate embedding dimensions (must be 128)
2. Validate name length (1-255 characters)
3. Sanitize file paths
4. Rate limit sensitive endpoints

---

## Environment Variables

```env
DATABASE_URL=postgresql://user:password@localhost:5432/facedb
API_KEYS=key1,key2,key3
SERVER_HOST=0.0.0.0
SERVER_PORT=8080
LOG_LEVEL=info
CORS_ORIGINS=http://localhost:3000
RATE_LIMIT_PER_MINUTE=100
```

---

## Docker Setup

### docker-compose.yml
```yaml
version: '3.8'

services:
  postgres:
    image: pgvector/pgvector:pg16
    environment:
      POSTGRES_DB: facedb
      POSTGRES_USER: postgres
      POSTGRES_PASSWORD: password
    ports:
      - "5432:5432"
    volumes:
      - postgres_data:/var/lib/postgresql/data

  rust-backend:
    build: .
    ports:
      - "8080:8080"
    environment:
      DATABASE_URL: postgresql://postgres:password@postgres:5432/facedb
    depends_on:
      - postgres

volumes:
  postgres_data:
```

---

## Testing Requirements

### Unit Tests
- CRUD operations
- Similarity calculations
- Validation logic

### Integration Tests
- API endpoints
- Database interactions
- Error handling

### Performance Tests
- Benchmark similarity search
- Test with various dataset sizes
- Measure query latency

---

## Monitoring & Logging

### Metrics to Track
- API request latency
- Database query time
- Similarity search accuracy
- Error rates
- Active connections

### Logging Format
```json
{
  "timestamp": "2026-01-18T10:30:00Z",
  "level": "info",
  "method": "POST",
  "path": "/api/v1/faces",
  "status": 201,
  "latency_ms": 45,
  "api_key_hash": "abc123..."
}
```

---

## Deployment Checklist

- [ ] PostgreSQL with pgvector installed and configured
- [ ] HNSW index created on embedding column
- [ ] API keys generated and configured
- [ ] CORS settings configured
- [ ] SSL/TLS enabled for production
- [ ] Connection pooling configured
- [ ] Rate limiting enabled
- [ ] Logging and monitoring setup
- [ ] Database backup strategy in place
- [ ] Health check endpoint accessible
- [ ] Load balancing configured (if needed)
