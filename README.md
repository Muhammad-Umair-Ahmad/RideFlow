# RideFlow

RideFlow is a comprehensive ride-hailing and ride-sharing web application built on Node.js, Express, Socket.io, and MySQL. It features a multi-role user system supporting Riders, Drivers, and Administrators, with real-time update handling, transaction history tracking, driver verification, automated commission calculations, wallet withdrawals, and ride pricing estimations.

---

## System Architecture and Features

### 1. Multi-Role User System
- **Supertype-Subtype Database Structure:** All accounts share the central `user` table, which holds core credentials, profile data, and verification statuses. The specialized roles (`rider`, `driver`, `admin`) extend the `user` table.
- **Riders:** Can book rides, view estimated fares, make cashless payments via their digital wallet, rate drivers, file complaints, and apply promo codes.
- **Drivers:** Can register vehicles, manage availability status (online, offline, on trip), view earnings summaries, request payouts, and complete accepted rides.
- **Administrators:** Oversee driver and vehicle verification, view platform revenue statistics (by city and payment method), create/manage promo codes, and handle complaints.

### 2. Real-Time Interactions (Socket.io)
- Automatic status propagation for driver location, trip states (requested, accepted, en route, in progress, completed, cancelled), and rider-driver match notifications.

### 3. Financial and Wallet Integration
- **Wallet System:** Each user is provisioned a wallet upon registration. Supports credit card, wallet-to-wallet, and cash payments.
- **Driver Earnings:** Configured with database triggers to automatically calculate a 20% platform commission and credit 80% of the fare directly to the driver's wallet upon trip completion.
- **Payout Requests:** Drivers can request wallet withdrawals, which can be approved and executed by administrators.

### 4. Advanced Database Automation
- **Fare Calculation Stored Procedure (`sp_calculate_fare`):** Estimates fares dynamically based on city, vehicle category (economy, premium, bike), distance, travel time, and a dynamic surge multiplier.
- **Auditing and Archiving Triggers:** Rides that are finalized (completed/cancelled) are automatically archived to the `ride_history` table using database triggers.
- **Rating Synchronization:** Triggers automatically recalculate the average rating for riders and drivers on new submissions and flag accounts falling below performance thresholds.

---

## Entity Relationship Diagram (ERD)

The database schema enforces relational constraints, cascading deletes, and strict checks. Below is the Entity Relationship Diagram modeled in Mermaid syntax:

```mermaid
erDiagram
    USER {
        int user_id PK
        varchar full_name
        varchar email UK
        varchar password_hash
        enum role
        varchar phone_number UK
        enum account_status
        datetime created_on
    }
    DRIVER {
        int driver_id PK, FK
        varchar licence_no UK
        varchar cnic UK
        varchar profile_pic
        enum verification_status
        enum availability_status
        int total_trips
        decimal average_rating
    }
    RIDER {
        int rider_id PK, FK
        decimal average_rating
    }
    ADMIN {
        int admin_id PK, FK
    }
    VEHICLE {
        int vehicle_id PK
        int driver_id FK
        varchar make
        varchar model
        varchar color
        varchar license_plate UK
        enum vehicle_type
        enum verification_status
        year year
    }
    LOCATION {
        int location_id PK
        text address
        decimal latitude
        decimal longitude
        varchar city
        varchar country
    }
    FARE_PRICING {
        int pricing_id PK
        varchar city
        enum vehicle_type
        decimal base_rate
        decimal per_km_rate
        decimal per_minute_rate
        decimal surge_multiplier
    }
    PROMO_CODE {
        int promo_id PK
        int admin_id FK
        varchar code UK
        enum discount_type
        decimal discount_value
        int usage_limit
        int usage_count
        datetime expiry_date
        decimal min_fare
    }
    RIDES {
        int ride_id PK
        int rider_id FK
        int driver_id FK
        int vehicle_id FK
        int pickup_loc_id FK
        int drop_loc_id FK
        enum ride_status
        decimal fare
        decimal distance
        int duration_in_minutes
        datetime scheduled_at
        datetime requested_at
        datetime started_at
        datetime end_time
    }
    PAYMENT {
        int payment_id PK
        int rider_id FK
        int ride_id FK "UK"
        int promo_id FK
        decimal amount
        enum status
        datetime date
        enum method
    }
    COMPLAINTS {
        int complaint_id PK
        int user_id FK
        int ride_id FK
        text description
        enum status
        enum filed_by
        datetime created_at
    }
    RATING {
        int rating_id PK
        int ride_id FK
        int rated_user_id FK
        int rated_by_user_id FK
        int score
        text comment
        datetime rated_at
    }
    RIDE_HISTORY {
        int history_id PK
        int ride_id
        int rider_id FK
        int driver_id FK
        int vehicle_id FK
        int pickup_loc_id FK
        int drop_loc_id FK
        enum final_status
        decimal fare
        decimal distance
        int duration_in_minutes
        datetime requested_at
        datetime started_at
        datetime end_time
        datetime archived_at
    }
    WALLET {
        int wallet_id PK
        int user_id FK "UK"
        decimal balance
    }
    DRIVER_EARNINGS {
        int earning_id PK
        int driver_id FK
        int ride_id FK "UK"
        decimal gross_amount
        decimal commission_amount
        decimal net_amount
    }
    ADMIN_NOTIFICATION {
        int notification_id PK
        text message
        int related_user_id FK
        bool is_read
        datetime created_at
    }
    PAYOUT_REQUEST {
        int payout_id PK
        int driver_id FK
        decimal amount
        enum status
        datetime requested_at
        datetime processed_at
    }

    USER ||--o| DRIVER : "extends"
    USER ||--o| RIDER : "extends"
    USER ||--o| ADMIN : "extends"
    USER ||--o| WALLET : "owns"
    USER ||--o| COMPLAINTS : "files / receives"
    USER ||--o| RATING : "is rated / rates"
    USER ||--o| ADMIN_NOTIFICATION : "relates to"

    DRIVER ||--o| VEHICLE : "registers"
    DRIVER ||--o| RIDES : "accepts"
    DRIVER ||--o| RIDE_HISTORY : "takes"
    DRIVER ||--o| DRIVER_EARNINGS : "earns"
    DRIVER ||--o| PAYOUT_REQUEST : "submits"

    RIDER ||--o| RIDES : "requests"
    RIDER ||--o| PAYMENT : "makes"
    RIDER ||--o| RIDE_HISTORY : "orders"

    ADMIN ||--o| PROMO_CODE : "creates"

    VEHICLE ||--o| RIDES : "assigned to"
    VEHICLE ||--o| RIDE_HISTORY : "used in"

    LOCATION ||--o| RIDES : "pickup/dropoff"
    LOCATION ||--o| RIDE_HISTORY : "pickup/dropoff"

    RIDES ||--|| PAYMENT : "billable by"
    RIDES ||--o| COMPLAINTS : "references"
    RIDES ||--o| RATING : "evaluated by"
    RIDES ||--|| DRIVER_EARNINGS : "generates"

    PROMO_CODE ||--o| PAYMENT : "discount applied"
```

---

## Getting Started

### Prerequisites
- Node.js (v16.x or higher)
- npm (v8.x or higher)
- MySQL Server (v8.0 or higher)

### Installation and Setup

1. **Clone the Repository:**
   ```bash
   git clone https://github.com/Muhammad-Umair-Ahmad/RideFlow.git
   cd RideFlow
   ```

2. **Install Dependencies:**
   ```bash
   npm install
   ```

3. **Database Setup:**
   - Log in to your MySQL terminal:
     ```bash
     mysql -u root -p
     ```
   - Import the database schema, stored procedures, and triggers:
     ```sql
     source projectDeliverable2 (24i-2545, 24i-0094, 24i-2013).sql;
     ```
   - This script creates a database named `rideflow`, runs table definition DDL statements, establishes constraints, and creates a default administrator user:
     - **Email:** `admin@rideflow.com`
     - **Password:** `admin123`

4. **Environment Variables Configuration:**
   - Create a `.env` file in the root directory and specify your database and port configurations:
     ```env
     DB_HOST=localhost
     DB_USER=root
     DB_PASSWORD=your_mysql_password
     DB_NAME=rideflow
     PORT=3000
     ```

5. **Run the Application:**
   - Start the server:
     ```bash
     npm start
     ```
   - Open your browser and navigate to `http://localhost:3000` to access the application landing page.
