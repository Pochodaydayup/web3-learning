# 第 3 章延伸阅读

## 必读

- [PostgreSQL 文档：Constraints](https://www.postgresql.org/docs/current/ddl-constraints.html)：理解主键、唯一约束、外键和检查约束，设计幂等写入的数据库底线。
- [Ponder 文档](https://ponder.sh/docs/)：查看 schema 定义、事件处理与索引器状态管理方式，对照本章实体表与游标设计。
- [The Graph 文档](https://thegraph.com/docs/en/)：理解 subgraph 的实体、不可变实体、派生实体和 mapping 写库模型。

## 进阶

- [PostgreSQL 文档：Materialized Views](https://www.postgresql.org/docs/current/rules-materializedviews.html)：了解物化视图刷新、查询和一致性的取舍，用于聚合层设计。
- [Drizzle ORM 文档](https://orm.drizzle.team/docs/overview)：如果你用 TypeScript ORM 管理 schema 和迁移，可参考其表定义与查询方式。
- [Prisma 文档](https://www.prisma.io/docs/)：了解另一类 schema-first ORM 的建模、迁移和事务写法，比较迁移成本。

## 实战

- [Ethereum 开发者文档：Blocks](https://ethereum.org/en/developers/docs/blocks/)：在设计区块日志与游标前复习区块头、哈希和父哈希之间的关系。
- [ethereum/execution-apis](https://github.com/ethereum/execution-apis)：核对日志对象和区块对象字段，避免把字段名或含义写错。
