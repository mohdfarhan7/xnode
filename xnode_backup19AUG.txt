from fastapi import FastAPI, Depends, HTTPException, status, Query, Form, File, UploadFile, Body, Path, Header, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse, RedirectResponse
from sqlalchemy.orm import Session
from sqlalchemy import Column, Integer, String, Boolean, DateTime, ForeignKey, JSON, Float, create_engine, Enum, text, Text
from sqlalchemy.ext.declarative import declarative_base
from sqlalchemy.orm import relationship, sessionmaker
from datetime import datetime, timedelta
from typing import Optional, Dict, List, Any, Union
import os
from pydantic import BaseModel, ConfigDict, Field, EmailStr
from urllib.parse import quote_plus
import logging
import sys
from dotenv import load_dotenv
from pydantic import validator
import random
import string
import re
from passlib.context import CryptContext
import smtplib
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart
from jose import jwt, JWTError
from shutil import copyfileobj
from fastapi.staticfiles import StaticFiles
import requests
from requests.auth import HTTPBasicAuth
import json
import hmac
import hashlib

# Load environment variables
load_dotenv()

# NOWPayments configuration
NOWPAYMENTS_API_KEY = "FFHRP8V-HSC4MEW-KV37E4M-BBDXW9C"
NOWPAYMENTS_PUBLIC_KEY = "8092d2ff-5482-4ddd-80fb-40dc5c206e92"
NOWPAYMENTS_BASE_URL = "https://api.nowpayments.io/v1"
NOWPAYMENTS_SANDBOX_URL = "https://api-sandbox.nowpayments.io/v1"  # Use for testing
NOWPAYMENTS_IPN_SECRET = "8mjhmbj/pcPfZPlDLjNHVFRJ6SLUuwh0"  # Hardcoded IPN secret

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s',
    handlers=[
        logging.StreamHandler(sys.stdout)
    ]
)
logger = logging.getLogger(__name__)

# Initialize FastAPI app
app = FastAPI(
    title="XNode Auth Service",
    description="Authentication service for XNode",
    version="1.0.0"
)
     
# Add static file serving
from fastapi.staticfiles import StaticFiles

# Create static directory if it doesn't exist
os.makedirs("static/profile_photos", exist_ok=True)

# Mount the static directory
app.mount("/static", StaticFiles(directory="static"), name="static")

# Add CORS middleware
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"]
)

# Database configuration
try:
    encoded_password = quote_plus('TECH@#aitechnotech2020')
    DATABASE_URL = f"postgresql://aitechnotech:{encoded_password}@localhost:5432/xnodedatabase"

    # Ensure the database URL starts with postgresql://
    if DATABASE_URL.startswith("postgres://"):
        DATABASE_URL = DATABASE_URL.replace("postgres://", "postgresql://", 1)

    engine = create_engine(DATABASE_URL, pool_pre_ping=True)
    SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)
    Base = declarative_base()
except Exception as e:
    logger.error(f"Failed to initialize database: {str(e)}")
    raise

# Database dependency
def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()

# Health check endpoint
@app.get("/health")
async def health_check():
    """Check the health of the service"""
    try:
        # Check database connection
        db = SessionLocal()
        try:
            db.execute("SELECT 1")
            db_status = True
        except Exception as e:
            logger.error(f"Database health check failed: {str(e)}")
            db_status = False
        finally:
            db.close()

        return {
            "status": "healthy" if db_status else "unhealthy",
            "database": "connected" if db_status else "disconnected",
            "timestamp": datetime.utcnow().isoformat()
        }
    except Exception as e:
        logger.error(f"Health check failed: {str(e)}")
        return {
            "status": "unhealthy",
            "error": str(e),
            "timestamp": datetime.utcnow().isoformat()
        }

@app.get("/test-my-nodes")
async def test_my_nodes():
    """Simple test endpoint to verify the server is running"""
    return {
        "status": "1",
        "message": "Server is running and /my-nodes endpoint is accessible",
        "timestamp": datetime.utcnow().isoformat()
    }

# Database Models
class User(Base):
    __tablename__ = "users"
    id = Column(Integer, primary_key=True)
    user_name = Column(String, nullable=True)
    email = Column(String, unique=True, index=True)
    hashed_password = Column(String, nullable=True)
    is_email_verified = Column(Boolean, default=False)
    email_otp = Column(String, nullable=True)
    email_otp_expires = Column(DateTime, nullable=True)
    referred_by = Column(String, nullable=True)
    referral_code = Column(String, nullable=True)
    otp = Column(String, nullable=True)
    otp_expires = Column(DateTime, nullable=True)
    first_name = Column(String, nullable=True)
    last_name = Column(String, nullable=True)
    company_name = Column(String, nullable=True)
    role = Column(String, nullable=True)
    profile_photo = Column(String, nullable=True)
    date_of_birth = Column(String, nullable=True)
    present_address = Column(String, nullable=True)
    permanent_address = Column(String, nullable=True)
    city = Column(String, nullable=True)
    postal_code = Column(String, nullable=True)
    country = Column(String, nullable=True)
    nationality = Column(String, nullable=True)  # Added for KYC
    address = Column(String, nullable=True)      # Added for KYC
    gender = Column(String, nullable=True)       # Added for KYC
    is_admin = Column(Boolean, default=False)
    wallet_address = Column(String, unique=True, nullable=True)
    is_active = Column(Boolean, default=True)
    phone_number = Column(String, nullable=True)
    created_at = Column(DateTime, default=datetime.utcnow)
    updated_at = Column(DateTime, onupdate=datetime.utcnow)
    is_password = Column(Boolean, default=False)  # Flag for password reset
    kyc_status = Column(String, default="pending")  # new field: pending, approved, rejected
    kyc_response = Column(Text, nullable=True) # New column for storing full iDenfy response

# Pydantic Models
class UserCreate(BaseModel):
    email: EmailStr
    password: str
    full_name: str

    model_config = ConfigDict(from_attributes=True)

class UserResponse(BaseModel):
    id: int
    email: EmailStr
    full_name: str
    wallet_address: Optional[str] = None
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)

# --- Admin Section ---
class Admin(Base):
    __tablename__ = "admins"
    id = Column(Integer, primary_key=True)
    email = Column(String, unique=True, index=True)
    password = Column(String)
    full_name = Column(String, nullable=True)
    role = Column(String, nullable=True)
    is_active = Column(Boolean, default=True)
    last_login = Column(DateTime, nullable=True)
    created_at = Column(DateTime, default=datetime.utcnow)
    updated_at = Column(DateTime, onupdate=datetime.utcnow)

class AdminLogin(BaseModel):
    email: EmailStr
    password: str

    model_config = ConfigDict(from_attributes=True)

class AdminResponse(BaseModel):
    id: int
    email: EmailStr
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)

class AdminLoginResponse(BaseModel):
    status: str
    id: int
    email: EmailStr
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)

# Payment Models
class PaymentCreate(BaseModel):
    node_id: int = Field(..., description="Node ID to purchase")
    pay_currency: Optional[str] = Field(None, description="Preferred cryptocurrency to pay with")
    success_url: Optional[str] = Field(None, description="Success redirect URL")
    cancel_url: Optional[str] = Field(None, description="Cancel redirect URL")

    model_config = ConfigDict(from_attributes=True)

class PaymentResponse(BaseModel):
    payment_id: str
    order_id: str
    amount: float
    currency: str
    payment_url: str
    invoice_url: Optional[str] = None
    expires_at: Optional[datetime] = None
    status: str

    model_config = ConfigDict(from_attributes=True)

# Add Contact model
class Contact(Base):
    __tablename__ = "contacts"
    id = Column(Integer, primary_key=True)
    full_name = Column(String, nullable=False)
    email = Column(String, nullable=False)
    details = Column(Text, nullable=False)
    created_at = Column(DateTime, default=datetime.utcnow)
    status = Column(String, default="pending")  # pending, responded, archived

# Add Notification model
class Notification(Base):
    __tablename__ = "notifications"
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey('users.id'), nullable=True)
    type = Column(String, nullable=False)  # node_purchase, support_message, kyc_verified, user_registered, etc.
    title = Column(String, nullable=False)
    message = Column(String, nullable=False)
    is_read = Column(Boolean, default=False)
    created_at = Column(DateTime, default=datetime.utcnow)
    user = relationship("User", backref="notifications")

# Add Referral model
class Referral(Base):
    __tablename__ = "referrals"
    id = Column(Integer, primary_key=True)
    referrer_id = Column(Integer, ForeignKey('users.id'))
    referred_id = Column(Integer, ForeignKey('users.id'))
    referral_code = Column(String)
    status = Column(String)
    created_at = Column(DateTime, default=datetime.utcnow)
    referrer = relationship("User", foreign_keys=[referrer_id], backref="referrals_made")
    referred = relationship("User", foreign_keys=[referred_id], backref="referrals_received")

# --- Node Purchase Model ---
class UserNode(Base):
    __tablename__ = "user_nodes"
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey('users.id'), nullable=False)
    node_id = Column(Integer, nullable=False)
    payment_id = Column(String, unique=True, nullable=False)
    status = Column(String, nullable=False)
    purchased_at = Column(DateTime, default=datetime.utcnow)
    order_total = Column(String, nullable=True)  # New field
    purchase_date = Column(DateTime, default=datetime.utcnow)  # New field
    user = relationship("User", backref="nodes")

# --- Payment Model for NOWPayments ---
class Payment(Base):
    __tablename__ = "payments"
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey('users.id'), nullable=False)
    node_id = Column(Integer, nullable=True)  # For node purchases
    nowpayments_payment_id = Column(String, unique=True, nullable=False)  # NOWPayments payment ID
    order_id = Column(String, unique=True, nullable=False)  # Our internal order ID
    amount = Column(Float, nullable=False)  # Amount in USD
    currency = Column(String, nullable=False, default="USD")  # Payment currency
    pay_currency = Column(String, nullable=True)  # Crypto currency to pay with
    payment_status = Column(String, nullable=False, default="waiting")  # waiting, confirming, confirmed, failed, refunded
    payment_url = Column(String, nullable=True)  # NOWPayments payment URL
    invoice_url = Column(String, nullable=True)  # NOWPayments invoice URL
    created_at = Column(DateTime, default=datetime.utcnow)
    updated_at = Column(DateTime, default=datetime.utcnow, onupdate=datetime.utcnow)
    expires_at = Column(DateTime, nullable=True)
    nowpayments_response = Column(Text, nullable=True)  # Store full NOWPayments response
    ipn_callbacks = Column(Text, nullable=True)  # Store IPN callback data
    user = relationship("User", backref="payments")

# --- Server Details Model (for managing provisioned server info) ---
class ServerDetails(Base):
    __tablename__ = "server_details"
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey('users.id'), nullable=False)
    node_id = Column(Integer, nullable=True)
    payment_id = Column(String, nullable=True)
    server_id = Column(String, nullable=True)
    status = Column(String, nullable=True)
    location = Column(String, nullable=True)
    ip_address = Column(String, nullable=True)
    hardware_specs = Column(Text, nullable=True)
    software_specs = Column(Text, nullable=True)
    ownership = Column(String, nullable=True)
    created_at = Column(DateTime, default=datetime.utcnow)
    updated_at = Column(DateTime, default=datetime.utcnow, onupdate=datetime.utcnow)

    user = relationship("User")

# Add helper functions/constants
from passlib.context import CryptContext
SECRET_KEY = "xnode_auth_secret_key_2024"
ALGORITHM = "HS256"
# Update ACCESS_TOKEN_EXPIRE_MINUTES to use environment variable if set
ACCESS_TOKEN_EXPIRE_MINUTES = int(os.getenv("ACCESS_TOKEN_EXPIRE_MINUTES", 43200))  # 30 days default
pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto", bcrypt__rounds=12)

def create_access_token(data: dict, expires_delta=None):
    to_encode = data.copy()
    if expires_delta:
        expire = datetime.utcnow() + expires_delta
    else:
        expire = datetime.utcnow() + timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES)
    to_encode.update({"exp": expire})
    encoded_jwt = jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)
    return encoded_jwt

def generate_referral_code(user_id, user_name):
    base = (user_name or "user")[:3].upper() + str(user_id)
    suffix = ''.join(random.choices(string.ascii_uppercase + string.digits, k=3))
    return base + suffix

def validate_email(email: str) -> bool:
    """Simple email validation using regex."""
    email_regex = r"^[\w\.-]+@[\w\.-]+\.\w+$"
    return re.match(email_regex, email) is not None

def validate_password(password: str) -> bool:
    # At least 8 characters, one number, one special character
    password_regex = r'^(?=.*[A-Za-z])(?=.*\d)(?=.*[@$!%*#?&])[A-Za-z\d@$!%*#?&]{8,}$'
    return bool(re.match(password_regex, password))

def generate_otp(length=4):
    """Generate a random numeric OTP of given length (default 4)."""
    return ''.join(random.choices(string.digits, k=length))

def get_node_id_from_amount(amount: float) -> int:
    """Determine node_id based on payment amount"""
    if amount in [2, 2.0, 0.1]:
        return 1  # Basic Node
    elif amount in [4, 4.0, 0.5]:
        return 2  # Pro Node
    elif amount in [1, 1.0, 0.3]:
        return 3  # Flexi Plan
    else:
        return 0  # Generic

def send_verification_email(to_email, otp):
    smtp_server = "smtp.gmail.com"
    smtp_port = 587
    from_email = "hello@astranodes.com"
    password = "qenk zpws jmvl colj"

    subject = "ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â°ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¸ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ Your OTP Code for XNODE"

    # Hosted logo URL (replace with your actual hosted path!)
    logo_url = "https://xnodeclouds.netlify.app/assets/img/logo.png"

    html_body = f"""
    <html>
      <body style="margin: 0; padding: 0; background-color: #f6f6f6;">
        <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="background-color: #f6f6f6;">
          <tr>
            <td align="center" style="padding: 40px 10px;">
              <table role="presentation" width="600" cellspacing="0" cellpadding="0" border="0" style="background-color: #ffffff; border-radius: 8px; overflow: hidden;">
                <tr>
                  <td align="center" style="background: linear-gradient(90deg, #ff007b, #7d2ae8); padding: 20px;">
                    <img src="{logo_url}" alt="XNODE Logo" width="150" style="display: block; max-width: 150px; height: auto;" />
                  </td>
                </tr>
                <tr>
                  <td style="padding: 30px; font-family: Arial, sans-serif; color: #333333;">
                    <h2 style="margin: 0 0 20px;">Hello!</h2>
                    <p style="font-size: 16px; color: #555555;">
                      Thank you for using <strong>XNODE</strong>. Your One-Time Password (OTP) is:
                    </p>
                    <p style="font-size: 28px; color: #7d2ae8; font-weight: bold; margin: 20px 0;">{otp}</p>
                    <p style="font-size: 14px; color: #777777;">
                      Please enter this code in the app to complete your verification. 
                      If you did not request this, you can safely ignore this email.
                    </p>
                  </td>
                </tr>
                <tr>
                  <td style="background-color: #f1f1f1; padding: 20px; text-align: center; font-size: 12px; color: #999999;">
                   ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â© 2025 XNODE. All rights reserved.
                  </td>
                </tr>
              </table>
            </td>
          </tr>
        </table>
      </body>
    </html>
    """

    # Plain-text fallback
    plain_text = f"""\
Hello,

Your XNODE OTP is: {otp}

If you didn't request this, please ignore this email.

Thanks,
XNODE Team
"""

    msg = MIMEMultipart("alternative")
    msg["From"] = from_email
    msg["To"] = to_email
    msg["Subject"] = subject

    msg.attach(MIMEText(plain_text, "plain"))
    msg.attach(MIMEText(html_body, "html"))

    try:
        server = smtplib.SMTP(smtp_server, smtp_port)
        server.starttls()
        server.login(from_email, password)
        server.sendmail(from_email, to_email, msg.as_string())
        server.quit()
        print("Verification email sent successfully.")
    except Exception as e:
        print(f"Failed to send email: {e}")
        raise


def send_admin_credentials_email(to_email, password, full_name, role):
    """Send admin credentials email to new staff/admin"""
    smtp_server = "smtp.gmail.com"
    smtp_port = 587
    from_email = "hello@astranodes.com"
    email_password = "qenk zpws jmvl colj"

    subject = "Your XNODE Admin Account Credentials"

    # Hosted logo URL
    logo_url = "https://xnodeclouds.netlify.app/assets/img/logo.png"

    html_body = f"""
    <html>
      <body style="margin: 0; padding: 0; background-color: #f6f6f6;">
        <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="background-color: #f6f6f6;">
          <tr>
            <td align="center" style="padding: 40px 10px;">
              <table role="presentation" width="600" cellspacing="0" cellpadding="0" border="0" style="background-color: #ffffff; border-radius: 8px; overflow: hidden;">
                <tr>
                  <td align="center" style="background: linear-gradient(90deg, #ff007b, #7d2ae8); padding: 20px;">
                    <img src="{logo_url}" alt="XNODE Logo" width="150" style="display: block; max-width: 150px; height: auto;" />
                  </td>
                </tr>
                <tr>
                  <td style="padding: 30px; font-family: Arial, sans-serif; color: #333333;">
                    <h2 style="margin: 0 0 20px;">Welcome to XNODE Admin Panel!</h2>
                    <p style="font-size: 16px; color: #555555;">
                      Hello <strong>{full_name}</strong>,<br><br>
                      Your admin account has been created successfully with the role: <strong>{role}</strong>
                    </p>
                    <div style="background-color: #f8f9fa; border: 1px solid #e9ecef; border-radius: 8px; padding: 20px; margin: 20px 0;">
                      <h3 style="margin: 0 0 15px; color: #333333;">Your Login Credentials:</h3>
                      <p style="margin: 5px 0; font-size: 14px;"><strong>Email:</strong> {to_email}</p>
                      <p style="margin: 5px 0; font-size: 14px;"><strong>Password:</strong> <span style="background-color: #fff3cd; padding: 2px 6px; border-radius: 4px; font-family: monospace;">{password}</span></p>
                    </div>
                    <p style="font-size: 14px; color: #777777;">
                      <strong>Important:</strong> Please change your password after your first login for security purposes.
                    </p>
                    <p style="font-size: 14px; color: #777777;">
                      If you have any questions, please contact the system administrator.
                    </p>
                  </td>
                </tr>
                <tr>
                  <td style="background-color: #f1f1f1; padding: 20px; text-align: center; font-size: 12px; color: #999999;">
                   ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â© 2025 XNODE. All rights reserved.
                  </td>
                </tr>
              </table>
            </td>
          </tr>
        </table>
      </body>
    </html>
    """

    # Plain-text fallback
    plain_text = f"""\
Welcome to XNODE Admin Panel!

Hello {full_name},

Your admin account has been created successfully with the role: {role}

Your Login Credentials:
Email: {to_email}
Password: {password}

Important: Please change your password after your first login for security purposes.

If you have any questions, please contact the system administrator.

Thanks,
XNODE Team
"""

    msg = MIMEMultipart("alternative")
    msg["From"] = from_email
    msg["To"] = to_email
    msg["Subject"] = subject

    msg.attach(MIMEText(plain_text, "plain"))
    msg.attach(MIMEText(html_body, "html"))

    try:
        server = smtplib.SMTP(smtp_server, smtp_port)
        server.starttls()
        server.login(from_email, email_password)
        server.sendmail(from_email, to_email, msg.as_string())
        server.quit()
        print("Admin credentials email sent successfully.")
    except Exception as e:
        print(f"Failed to send admin credentials email: {e}")
        raise

def create_notification(db: Session, user_id: int = None, notification_type: str = None, title: str = None, message: str = None):
    """Helper function to create notifications"""
    try:
        notification = Notification(
            user_id=user_id,
            type=notification_type,
            title=title,
            message=message
        )
        db.add(notification)
        db.commit()
        logger.info(f"Notification created: {notification_type} - {title}")
    except Exception as e:
        db.rollback()
        logger.error(f"Failed to create notification: {str(e)}")

def send_contact_email_to_owner(full_name, email, details):
    smtp_server = "smtp.gmail.com"
    smtp_port = 587
    from_email = "hello@astranodes.com"
    password = "qenk zpws jmvl colj"  # App Password
    owner_email = "hello@astranodes.com"  

    subject = "New Contact Us Submission"
    body = f"Full Name: {full_name}\nEmail: {email}\nDetails:\n{details}"

    msg = MIMEMultipart()
    msg["From"] = from_email
    msg["To"] = owner_email
    msg["Subject"] = subject
    msg.attach(MIMEText(body, "plain"))

    try:
        server = smtplib.SMTP(smtp_server, smtp_port)
        server.starttls()
        server.login(from_email, password)
        server.sendmail(from_email, owner_email, msg.as_string())
        server.quit()
    except Exception as e:
        print(f"Failed to send contact email: {e}")
        raise

# Initialize database
def init_db():
    try:
        # Create all tables defined by Base
        Base.metadata.create_all(bind=engine)
        logger.info("Database initialized successfully")

    except Exception as e:
        logger.error(f"Failed to initialize database: {str(e)}")
        raise

def create_default_admin(db: Session):
    """Create default admin user if it doesn't exist"""
    try:
        # Remove any existing admin accounts with old credentials
        old_admin = db.query(Admin).filter(Admin.email == "admin@gmail.com").first()
        if old_admin:
            db.delete(old_admin)
            db.commit()
            logger.info("Removed old admin account with admin@gmail.com")
        
        # Check if super admin exists
        default_admin = db.query(Admin).filter(Admin.email == "superadmin@gmail.com").first()
        if not default_admin:
            # Create default admin with hashed password
            hashed_password = pwd_context.hash("Superadmin@123")
            default_admin = Admin(
                email="superadmin@gmail.com",
                password=hashed_password,
                full_name="SUPER ADMIN",
                role="Super Admin",
                is_active=True
            )
            db.add(default_admin)
            db.commit()
            logger.info("Default super admin user created successfully")
        else:
            logger.info("Super admin already exists")
    except Exception as e:
        db.rollback()
        logger.error(f"Failed to create default admin: {str(e)}")
        raise

# Startup event
@app.on_event("startup")
async def startup_event():
    try:
        logger.info("Starting up XNode Auth service...")
        init_db()
        # Create default admin user
        db = SessionLocal()
        try:
            create_default_admin(db)
        finally:
            db.close()
        logger.info("XNode Auth service started successfully")
    except Exception as e:
        logger.error(f"Failed to start XNode Auth service: {str(e)}")
        raise

# Shutdown event
@app.on_event("shutdown")
async def shutdown_event():
    logger.info("Shutting down XNode Auth service...")

# --- ADMIN SECTION ---

# Admin authentication dependency
def get_current_admin(Authorization: str = Header(...), db: Session = Depends(get_db)):
    """
    Verify admin JWT token and return admin user.
    """
    if not Authorization.startswith("Bearer "):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED, 
            detail="Invalid or missing Authorization header"
        )
    
    token = Authorization.split(" ", 1)[1]
    try:
        payload = jwt.decode(token, SECRET_KEY, algorithms=[ALGORITHM])
        admin_email = payload.get("sub")
        if not admin_email:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED, 
                detail="Invalid token payload"
            )
    except JWTError as e:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED, 
            detail=f"Invalid or expired token: {str(e)}"
        )
    
    # Check if it's an admin token (we'll use a special prefix for admin tokens)
    if not admin_email.startswith("admin_"):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN, 
            detail="Access denied. Admin privileges required"
        )
    
    # Extract actual admin email (remove admin_ prefix)
    actual_admin_email = admin_email.replace("admin_", "", 1)
    
    admin = db.query(Admin).filter(Admin.email == actual_admin_email).first()
    if not admin:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, 
            detail="Admin not found"
        )
    
    return admin

@app.post("/admin/login", tags=["Admin"])
async def admin_login(
    login_data: AdminLogin,
    db: Session = Depends(get_db)
):
    """
    Admin login endpoint.
    Validates admin credentials and returns admin details with JWT token if successful.
    """
    try:
        # Hardcoded super admin credentials
        if login_data.email == "superadmin@gmail.com" and login_data.password == "Superadmin@123":
            # Create admin JWT token with special prefix
            admin_email_for_token = f"admin_superadmin@gmail.com"
            access_token_expires = timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES)
            access_token = create_access_token(
                data={"sub": admin_email_for_token},
                expires_delta=access_token_expires
            )

            return {
                "status": "1",
                "message": "Super ",
                "admin": {
                    "id": 1,
                    "email": "superadmin@gmail.com",
                    "full_name": "SUPER ADMIN",
                    "role": "Super Admin",
                    "created_at": "2025-07-28T13:02:54.392987"
                },
                "token": access_token
            }
        
        # Check if they're trying to use old credentials
        if login_data.email == "admin@gmail.com":
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Please login with Super Admin credentials"
            )
        
        # Check database for staff/admin accounts
        admin = db.query(Admin).filter(Admin.email == login_data.email).first()
        if not admin:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid email or password"
            )

        # Verify password for database admin
        if not pwd_context.verify(login_data.password, admin.password):
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid email or password"
            )

        # Update last login time
        admin.last_login = datetime.utcnow()
        db.commit()

        # Create admin JWT token with special prefix
        admin_email_for_token = f"admin_{admin.email}"
        access_token_expires = timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES)
        access_token = create_access_token(
            data={"sub": admin_email_for_token},
            expires_delta=access_token_expires
        )

        return {
            "status": "1",
            "message": "Login successful",
            "admin": {
                "id": admin.id,
                "email": admin.email,
                "full_name": admin.full_name,
                "role": admin.role,
                "created_at": admin.created_at
            },
            "token": access_token
        }

    except HTTPException as he:
        raise he
    except Exception as e:
        logger.error(f"Unexpected error during admin login: {str(e)}")
        # Log more details for debugging
        logger.error(f"Login data: {login_data.email}")
        logger.error(f"Admin found: {admin is not None if 'admin' in locals() else 'No admin variable'}")
        if 'admin' in locals() and admin:
            logger.error(f"Admin password hash: {admin.password[:20]}...")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"An unexpected error occurred during login: {str(e)}"
        )

@app.get("/admin/users", tags=["Admin"])
async def get_all_users(
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    """
    Admin endpoint to get all users with their details.
    Returns: User ID, Email, Status, KYC Status
    """
    try:
        # Get all users with their basic info
        users = db.query(User).all()
        
        user_list = []
        for user in users:
            # Determine user status
            if user.is_active and user.is_email_verified:
                status = "Active"
            elif user.is_email_verified:
                status = "Email Verified"
            elif user.is_active:
                status = "Active"
            else:
                status = "Inactive"
            
            # Determine KYC status
            kyc_status = user.kyc_status if user.kyc_status else "Not Started"
            
            user_list.append({
                "id": user.id,
                "user": f"{user.first_name or 'N/A'} {user.last_name or 'N/A'}",
                "email": user.email,
                "status": status,
                "kyc": kyc_status.title(),
                "created_at": user.created_at.strftime("%Y-%m-%d %H:%M:%S") if user.created_at else None
            })
        
        return {
            "status": "1",
            "message": "Users retrieved successfully",
            "total_users": len(user_list),
            "users": user_list
        }
        
    except Exception as e:
        logger.error(f"Failed to fetch users: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to fetch users"
        )

@app.get("/admin/contacts", tags=["Admin"])
async def get_all_contacts(
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    """
    Admin endpoint to get all contact form submissions.
    """
    try:
        # Get all contact submissions
        contacts = db.query(Contact).order_by(Contact.created_at.desc()).all()
        
        contact_list = []
        for contact in contacts:
            contact_list.append({
                "id": contact.id,
                "full_name": contact.full_name,
                "email": contact.email,
                "details": contact.details,
                "status": contact.status,
                "created_at": contact.created_at.strftime("%Y-%m-%d %H:%M:%S") if contact.created_at else None
            })
        
        return {
            "status": "1",
            "message": "Contact submissions retrieved successfully",
            "total_contacts": len(contact_list),
            "contacts": contact_list
        }
        
    except Exception as e:
        logger.error(f"Failed to fetch contacts: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to fetch contacts"
        )

@app.get("/admin/dashboard", tags=["Admin"])
async def get_admin_dashboard(
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    """
    Admin dashboard endpoint to get key statistics.
    Returns: Active Users, Servers Deployed, Tickets, Revenue, Monthly Revenue
    """
    try:
        # Get total active users (email verified and active)
        active_users = db.query(User).filter(
            User.is_active == True,
            User.is_email_verified == True
        ).count()
        
        # Get total servers deployed (nodes purchased with status "Active")
        servers_deployed = db.query(UserNode).filter(
            UserNode.status == "Active"
        ).count()
        
        # Get total tickets (contact form submissions)
        tickets = db.query(Contact).count()
        
        # Calculate total revenue from successful node purchases
        node_plans = {
            1: 2,  # Basic Node
            2: 4,  # Pro Node  
            3: 1    # Flexi Plan
        }
        
        total_revenue = 0
        successful_nodes = db.query(UserNode).filter(
            UserNode.status == "Active"
        ).all()
        
        # Calculate monthly revenue organized by year starting with 2025
        monthly_revenue_by_year = {}
        current_date = datetime.utcnow()
        
        # Start from 2025 and go backwards
        start_year = 2025
        current_year = current_date.year
        current_month = current_date.month
        
        for year in range(start_year, current_year - 1, -1):
            monthly_revenue_by_year[year] = {}
            
            # For each year, get all 12 months
            for month in range(12, 0, -1):
                # Create date for this month
                if year == current_year and month > current_month:
                    # Skip future months
                    continue
                    
                month_date = datetime(year, month, 1)
                month_start = month_date
                
                # Calculate month end
                if month == 12:
                    month_end = datetime(year + 1, 1, 1)
                else:
                    month_end = datetime(year, month + 1, 1)
                
                # Get nodes purchased in this month
                month_nodes = db.query(UserNode).filter(
                    UserNode.status == "Active",
                    UserNode.purchased_at >= month_start,
                    UserNode.purchased_at < month_end
                ).all()
                
                month_revenue = 0
                for node in month_nodes:
                    plan_price = node_plans.get(node.node_id, 0)
                    month_revenue += plan_price
                    total_revenue += plan_price
                
                monthly_revenue_by_year[year][month] = month_revenue
        
        # Sort years and months (newest first)
        sorted_monthly_revenue = {}
        for year in sorted(monthly_revenue_by_year.keys(), reverse=True):
            sorted_monthly_revenue[year] = {}
            for month in sorted(monthly_revenue_by_year[year].keys(), reverse=True):
                sorted_monthly_revenue[year][month] = monthly_revenue_by_year[year][month]
        
        return {
            "status": "1",
            "message": "Dashboard statistics retrieved successfully",
            "dashboard": {
                "active_users": active_users,
                "servers_deployed": servers_deployed,
                "tickets": tickets,
                "revenue": f"${total_revenue:,}",
                "monthly_revenue": sorted_monthly_revenue
            }
        }
        
    except Exception as e:
        logger.error(f"Failed to fetch dashboard stats: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to fetch dashboard statistics"
        )

@app.get("/admin/notifications", tags=["Admin"])
async def get_admin_notifications(
    current_admin: Admin = Depends(get_current_admin),
    limit: int = Query(50, description="Number of notifications to return"),
    offset: int = Query(0, description="Number of notifications to skip"),
    unread_only: bool = Query(False, description="Show only unread notifications"),
    db: Session = Depends(get_db)
):
    """
    Admin endpoint to get all notifications.
    """
    try:
        # Build query
        query = db.query(Notification).order_by(Notification.created_at.desc())
        
        # Filter for unread only if requested
        if unread_only:
            query = query.filter(Notification.is_read == False)
        
        # Apply pagination
        total_count = query.count()
        notifications = query.offset(offset).limit(limit).all()
        
        notification_list = []
        for notification in notifications:
            user_info = None
            if notification.user:
                user_info = {
                    "id": notification.user.id,
                    "name": f"{notification.user.first_name or ''} {notification.user.last_name or ''}".strip() or notification.user.user_name,
                    "email": notification.user.email
                }
            
            notification_list.append({
                "id": notification.id,
                "type": notification.type,
                "title": notification.title,
                "message": notification.message,
                "is_read": notification.is_read,
                "created_at": notification.created_at.strftime("%Y-%m-%d %H:%M:%S") if notification.created_at else None,
                "user": user_info
            })
        
        return {
            "status": "1",
            "message": "Notifications retrieved successfully",
            "total_count": total_count,
            "unread_count": db.query(Notification).filter(Notification.is_read == False).count(),
            "notifications": notification_list
        }
        
    except Exception as e:
        logger.error(f"Failed to fetch notifications: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to fetch notifications"
        )

# Pydantic model for delete user request
class DeleteUserRequest(BaseModel):
    user_id: int = Field(..., description="ID of the user to delete")
    reason: Optional[str] = Field(None, description="Reason for deletion")

@app.delete("/admin/users", tags=["Admin"])
async def delete_user(
    delete_data: DeleteUserRequest = Body(..., description="User deletion data"),
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    """
    Admin endpoint to delete a user.
    This will permanently delete the user and all associated data.
    """
    try:
        user_id = delete_data.user_id
        reason = delete_data.reason
        
        # Find the user
        user = db.query(User).filter(User.id == user_id).first()
        if not user:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="User not found"
            )
        
        # Store user info for logging before deletion
        user_email = user.email
        user_name = f"{user.first_name or ''} {user.last_name or ''}".strip() or user.user_name
        
        # Delete associated data first (foreign key constraints)
        # Delete notifications
        db.query(Notification).filter(Notification.user_id == user_id).delete()
        
        # Delete referrals where user is referrer or referred
        db.query(Referral).filter(
            (Referral.referrer_id == user_id) | (Referral.referred_id == user_id)
        ).delete()
        
        # Delete user nodes
        db.query(UserNode).filter(UserNode.user_id == user_id).delete()
        
        # Delete the user
        db.delete(user)
        db.commit()
        
        # Create notification for admin about the deletion
        notification_message = f"User {user_name} ({user_email}) has been deleted by admin"
        if reason:
            notification_message += f". Reason: {reason}"
            
        create_notification(
            db=db,
            notification_type="user_deleted",
            title="User Deleted",
            message=notification_message
        )
        
        logger.info(f"User {user_name} ({user_email}) with ID {user_id} has been deleted. Reason: {reason}")
        
        return {
            "status": "1",
            "message": f"User {user_name} has been deleted successfully",
            "deleted_user": {
                "id": user_id,
                "name": user_name,
                "email": user_email,
                "reason": reason
            }
        }
        
    except HTTPException as he:
        raise he
    except Exception as e:
        db.rollback()
        logger.error(f"Failed to delete user {delete_data.user_id}: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to delete user"
        )

# Pydantic model for update user status request
class UpdateUserStatusRequest(BaseModel):
    user_id: int = Field(..., description="ID of the user to update")
    new_status: str = Field(..., description="New status for the user (active/inactive)")
    reason: Optional[str] = Field(None, description="Reason for status change")

@app.put("/admin/users/status", tags=["Admin"])
async def update_user_status(
    status_data: UpdateUserStatusRequest = Body(..., description="User status update data"),
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    """
    Admin endpoint to update user status.
    This allows admins to activate or deactivate user accounts.
    """
    try:
        user_id = status_data.user_id
        new_status = status_data.new_status
        reason = status_data.reason
        
        # Find the user
        user = db.query(User).filter(User.id == user_id).first()
        if not user:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="User not found"
            )
        
        # Validate status value
        new_status = new_status.lower().strip()
        if new_status not in ["active", "inactive"]:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Status must be either 'active' or 'inactive'"
            )
        
        # Store old status for logging
        old_status = "active" if user.is_active else "inactive"
        user_name = f"{user.first_name or ''} {user.last_name or ''}".strip() or user.user_name
        
        # Update user status
        user.is_active = (new_status == "active")
        db.commit()
        
        # Create notification for admin about the status change
        status_action = "activated" if user.is_active else "deactivated"
        notification_message = f"User {user_name} ({user.email}) has been {status_action} by admin"
        if reason:
            notification_message += f". Reason: {reason}"
            
        create_notification(
            db=db,
            notification_type="user_status_changed",
            title="User Status Updated",
            message=notification_message
        )
        
        logger.info(f"User {user_name} ({user.email}) status changed from {old_status} to {new_status}. Reason: {reason}")
        
        return {
            "status": "1",
            "message": f"User {user_name} status updated successfully",
            "user": {
                "id": user_id,
                "name": user_name,
                "email": user.email,
                "old_status": old_status,
                "new_status": new_status,
                "is_active": user.is_active,
                "reason": reason
            }
        }
        
    except HTTPException as he:
        raise he
    except Exception as e:
        db.rollback()
        logger.error(f"Failed to update user {user_id} status: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to update user status"
        )

# Pydantic model for get user profile request
class GetUserProfileRequest(BaseModel):
    user_id: int = Field(..., description="ID of the user to get profile for")

@app.post("/admin/users/profile", tags=["Admin"])
async def get_user_profile(
    profile_data: GetUserProfileRequest = Body(..., description="User profile request data"),
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    """
    Admin endpoint to get detailed user profile.
    Returns comprehensive user information including services, billing, tickets, and KYC status.
    """
    try:
        user_id = profile_data.user_id
        
        # Find the user
        user = db.query(User).filter(User.id == user_id).first()
        if not user:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="User not found"
            )
        
        # Get user's nodes (services)
        user_nodes = db.query(UserNode).filter(UserNode.user_id == user_id).all()
        
        # Node plan mapping
        node_plans = {
            1: {"name": "Basic Node", "price": 2},
            2: {"name": "Pro Node", "price": 4},
            3: {"name": "Flexi Plan", "price": 1}
        }
        
        # Process services (nodes)
        services = []
        for node in user_nodes:
            plan_info = node_plans.get(node.node_id, {"name": f"Node {node.node_id}", "price": 0})
            services.append({
                "service_name": plan_info["name"],
                "status": node.status,
                "payment_id": node.payment_id,
                "purchased_at": node.purchased_at.strftime("%Y-%m-%d %H:%M:%S") if node.purchased_at else None,
                "order_total": node.order_total
            })
        
        # Process billing (based on node purchases)
        billing = []
        for node in user_nodes:
            plan_info = node_plans.get(node.node_id, {"name": f"Node {node.node_id}", "price": 0})
            billing.append({
                "invoice_id": f"INV{node.payment_id}",
                "amount": f"${plan_info['price']}",
                "status": "Paid" if node.status == "Active" else "Unpaid",
                "service": plan_info["name"],
                "date": node.purchased_at.strftime("%Y-%m-%d") if node.purchased_at else None
            })
        
        # Get user's contact submissions (tickets)
        contacts = db.query(Contact).filter(Contact.email == user.email).all()
        tickets = []
        for contact in contacts:
            tickets.append({
                "ticket_id": f"#{contact.id}",
                "subject": contact.details[:50] + "..." if len(contact.details) > 50 else contact.details,
                "status": contact.status.title(),
                "created_at": contact.created_at.strftime("%Y-%m-%d %H:%M:%S") if contact.created_at else None,
                "details": contact.details
            })
        
        # Get user's notifications
        notifications = db.query(Notification).filter(Notification.user_id == user_id).order_by(Notification.created_at.desc()).limit(5).all()
        recent_notifications = []
        for notification in notifications:
            recent_notifications.append({
                "id": notification.id,
                "type": notification.type,
                "title": notification.title,
                "message": notification.message,
                "is_read": notification.is_read,
                "created_at": notification.created_at.strftime("%Y-%m-%d %H:%M:%S") if notification.created_at else None
            })
        
        # Get user's referrals
        referrals_made = db.query(Referral).filter(Referral.referrer_id == user_id).all()
        referrals_received = db.query(Referral).filter(Referral.referred_id == user_id).all()
        
        # Process referrals
        referrals_data = {
            "referrals_made": [
                {
                    "referred_user": {
                        "id": ref.referred.id,
                        "name": f"{ref.referred.first_name or ''} {ref.referred.last_name or ''}".strip() or ref.referred.user_name,
                        "email": ref.referred.email
                    },
                    "status": ref.status,
                    "created_at": ref.created_at.strftime("%Y-%m-%d %H:%M:%S") if ref.created_at else None
                } for ref in referrals_made
            ],
            "referrals_received": [
                {
                    "referrer_user": {
                        "id": ref.referrer.id,
                        "name": f"{ref.referrer.first_name or ''} {ref.referrer.last_name or ''}".strip() or ref.referrer.user_name,
                        "email": ref.referrer.email
                    },
                    "status": ref.status,
                    "created_at": ref.created_at.strftime("%Y-%m-%d %H:%M:%S") if ref.created_at else None
                } for ref in referrals_received
            ]
        }
        
        # Determine user status
        if user.is_active and user.is_email_verified:
            status = "Active"
        elif user.is_email_verified:
            status = "Email Verified"
        elif user.is_active:
            status = "Active"
        else:
            status = "Inactive"
        
        # Get profile photo URL
        profile_photo_url = None
        if user.profile_photo:
            if user.profile_photo.startswith('http'):
                profile_photo_url = user.profile_photo
            else:
                profile_photo_url = f"https://aitechnotech.in/xnode{user.profile_photo}"
        
        return {
            "status": "1",
            "message": "User profile retrieved successfully",
            "user_profile": {
                "user_name": f"{user.first_name or ''} {user.last_name or ''}".strip() or user.user_name,
                "services": services,
                "billing": billing,
                "tickets": tickets,
                "kyc_status": user.kyc_status or "Not Started"
            }
        }
        
    except HTTPException as he:
        raise he
    except Exception as e:
        logger.error(f"Failed to get user profile {user_id}: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to get user profile"
        )

# @app.put("/admin/notifications/{notification_id}/read", tags=["Admin"])
# async def mark_notification_read(
#     notification_id: int,
#     db: Session = Depends(get_db)
# ):
#     """
#     Mark a notification as read.
#     """
#     try:
#         notification = db.query(Notification).filter(Notification.id == notification_id).first()
#         if not notification:
#             raise HTTPException(
#                 status_code=status.HTTP_404_NOT_FOUND,
#                 detail="Notification not found"
#             )
        
#         notification.is_read = True
#         db.commit()
        
#         return {
#             "status": "1",
#             "message": "Notification marked as read"
#         }
        
#     except HTTPException as he:
#         raise he
#     except Exception as e:
#         db.rollback()
#         logger.error(f"Failed to mark notification as read: {str(e)}")
#         raise HTTPException(
#             status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
#             detail="Failed to mark notification as read"
#         )

# --- USER SECTION ---
# All endpoints below are tagged as 'USER SECTION'
 
def get_current_user(Authorization: str = Header(...), db: Session = Depends(get_db)):
    if not Authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Invalid or missing Authorization header.")
    token = Authorization.split(" ", 1)[1]
    try:
        payload = jwt.decode(token, SECRET_KEY, algorithms=[ALGORITHM])
        email = payload.get("sub")
        if not email:
            raise HTTPException(status_code=401, detail="Invalid token payload.")
    except JWTError as e:
        raise HTTPException(status_code=401, detail=f"Invalid or expired token: {str(e)}")
    user = db.query(User).filter(User.email == email).first()
    if not user:
        raise HTTPException(status_code=404, detail="User not found.")
    return user

@app.post("/register", tags=["USER SECTION"])
async def register_user(
    username: str = Form(...),
    email: str = Form(...),
    password: str = Form(...),
    confirm_password: str = Form(...),
    db: Session = Depends(get_db)
):
    try:
        if password != confirm_password:
            return {"status": "0", "message": "Passwords do not match."}
        if not validate_email(email):
            return {"status": "0", "message": "Invalid email format."}
        if not validate_password(password):
            return {"status": "0", "message": "Password must be at least 8 characters long and contain at least one number and one special character (@$!%*#?&)"}
        existing_user = db.query(User).filter(
            User.email == email,
            User.is_active == True,
            User.is_email_verified == True
        ).first()
        if existing_user:
            return {"status": "0", "message": "Email is already registered."}
        unverified_user = db.query(User).filter(
            User.email == email,
            User.is_active == False,
            User.is_email_verified == False
        ).first()
        email_otp = generate_otp(4)
        email_otp_expires = datetime.utcnow() + timedelta(minutes=10)
        if unverified_user:
            unverified_user.user_name = username.strip()
            unverified_user.hashed_password = pwd_context.hash(password)
            unverified_user.email_otp = email_otp
            unverified_user.email_otp_expires = email_otp_expires
            db.commit()
            db.refresh(unverified_user)
            send_verification_email(email, email_otp)
            return {
                "status": "1",
                "message": "Please verify your email with the OTP sent.",
                "id": str(unverified_user.id)
            }
        temp_user = User(
            user_name=username.strip(),
            email=email,
            hashed_password=pwd_context.hash(password),
            is_email_verified=False,
            email_otp=email_otp,
            email_otp_expires=email_otp_expires,
            is_active=False,
            profile_photo='https://aitechnotech.in/xnode/static/dummy.png'
        )
        db.add(temp_user)
        db.commit()
        db.refresh(temp_user)
        send_verification_email(email, email_otp)
        return {
            "status": "1",
            "message": "Please verify your email with the OTP sent.",
            "id": str(temp_user.id)
        }
    except Exception as e:
        db.rollback()
        print(f"Registration error: {str(e)}")
        return {"status": "0", "message": f"Registration failed. Please try again. Error: {str(e)}"}

@app.post("/verify-email-otp", tags=["USER SECTION"])
async def verify_email_otp(
    email: str = Form(...),
    otp: str = Form(...),
    db: Session = Depends(get_db)
):
    try:
        user = db.query(User).filter(User.email == email).first()
        if not user:
            return {"status": "0", "message": "Email not found. Please register first."}
        if not user.email_otp or not user.email_otp_expires:
            db.delete(user)
            db.commit()
            return {"status": "0", "message": "No OTP found. Please register again."}
        if datetime.utcnow() > user.email_otp_expires:
            db.delete(user)
            db.commit()
            return {"status": "0", "message": "OTP has expired. Please register again."}
        if user.email_otp != otp:
            return {"status": "0", "message": "Invalid OTP. Please try again."}
        referral_code = generate_referral_code(user.id, user.user_name)
        user.referral_code = referral_code
        user.is_email_verified = True
        user.is_active = True
        user.email_otp = None
        user.email_otp_expires = None
        if user.referred_by:
            referrer = db.query(User).filter(User.referral_code == user.referred_by).first()
            if referrer:
                referral = Referral(
                    referrer_id=referrer.id,
                    referred_id=user.id,
                    referral_code=user.referred_by,
                    status="completed"
                )
                db.add(referral)
        db.commit()
        access_token_expires = timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES)
        access_token = create_access_token(
            data={"sub": email},
            expires_delta=access_token_expires
        )
        return {
            "status": "1",
            "message": "Email verified successfully! You can now set up your profile.",
            "result": {
                "id": str(user.id),
                "email": user.email
            }
        }
    except Exception as e:
        db.rollback()
        print(f"Email verification error: {str(e)}")
        return {"status": "0", "message": "OTP verification failed. Please try again."}

@app.post("/login", tags=["USER SECTION"])
async def login(
    email: str = Form(...),
    password: str = Form(...),
    db: Session = Depends(get_db)
):
    try:
        user = db.query(User).filter(User.email == email).first()
        if not user:
            return {"status": "0", "message": "Email address not found. Please check your email or register."}
        if not pwd_context.verify(password, user.hashed_password):
            return {"status": "0", "message": "Incorrect password. Please try again."}
        if not user.is_email_verified:
            return {"status": "0", "message": "Please verify your email before logging in."}
        if not user.is_active:
            return {"status": "0", "message": "Your account is inactive. Please contact support."}
        access_token_expires = timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES)
        access_token = create_access_token(
            data={"sub": email},
            expires_delta=access_token_expires
        )
        return {
            "status": "1",
            "message": "Login successful",
            "result": {
                "id": str(user.id),
                "user_name": user.user_name,
                "email": user.email,
                "token": access_token,
                "is_admin": user.is_admin
            }
        }
    except Exception as e:
        print(f"Login error: {str(e)}")
        return {"status": "0", "message": "Login failed. Please try again."}

@app.post("/forgot-password", tags=["USER SECTION"])
async def forgot_password(email: str = Form(...), db: Session = Depends(get_db)):
    try:
        user = db.query(User).filter(User.email == email).first()
        if not user:
            return {"status": "0", "message": "Email address not found. Please check your email or register", "result": {}}
        if not user.is_active or not user.is_email_verified:
            return {"status": "0", "message": "Account is not active or email is not verified. Please complete registration first.", "result": {}}
        otp = generate_otp(4)
        otp_expires = datetime.utcnow() + timedelta(minutes=10)
        user.otp = otp
        user.otp_expires = otp_expires
        db.commit()
        send_verification_email(email, otp)
        return {
            "status": "1",
            "message": f"OTP has been sent to {email}",
            "result": {
                "email": email
            }
        }
    except Exception as e:
        db.rollback()
        print(f"Forgot password error: {str(e)}")
        return {"status": "0", "message": "Failed to send OTP. Please try again later", "result": {}}

@app.post("/verify-otp", tags=["USER SECTION"])
async def verify_otp(
    email: str = Form(...),
    otp: str = Form(...),
    db: Session = Depends(get_db)
):
    try:
        user = db.query(User).filter(User.email == email).first()
        if not user:
            return {"status": "0", "message": "Email address not found. Please check your email or register"}
        if not user.otp or not user.otp_expires:
            return {"status": "0", "message": "No OTP found. Please request a new OTP"}
        if datetime.utcnow() > user.otp_expires:
            return {"status": "0", "message": "OTP has expired. Please request a new OTP"}
        if user.otp != otp:
            return {"status": "0", "message": "Invalid OTP. Please enter the correct OTP"}
        user.otp = None
        user.otp_expires = None
        user.is_password = True  # Set flag after OTP verification
        db.commit()
        return {
            "status": "1",
            "message": "OTP verified successfully",
            "result": {
                "id": str(user.id),
                "email": user.email
            }
        }
    except Exception as e:
        db.rollback()
        print(f"OTP verification error: {str(e)}")
        return {"status": "0", "message": "OTP verification failed. Please try again."}

@app.post("/update-password", tags=["USER SECTION"])
async def update_password(
    email: str = Form(...),
    password: str = Form(...),
    confirm_password: str = Form(...),
    db: Session = Depends(get_db)
):
    try:
        user = db.query(User).filter(User.email == email).first()
        if not user:
            return {"status": "0", "message": "User not found. Please check your email address.", "result": {}}
        # Require account verification
        if not user.is_active or not user.is_email_verified:
            return {"status": "0", "message": "Account is not active or email is not verified. Please complete registration first.", "result": {}}
        # Only allow password update if is_password flag is True
        if not user.is_password:
            return {"status": "0", "message": "OTP verification required before updating password. Please verify OTP first.", "result": {}}
        if password != confirm_password:
            return {"status": "0", "message": "Passwords do not match."}
        if not validate_password(password):
            return {"status": "0", "message": "Password must be at least 8 characters long and contain at least one number and one special character (@$!%*#?&)", "result": {}}
        # Check if the new password is the same as the current password
        if pwd_context.verify(password, user.hashed_password):
            return {"status": "0", "message": "This is your current password. Please enter a new password.", "result": {}}
        hashed_password = pwd_context.hash(password)
        user.hashed_password = hashed_password
        user.is_password = False  # Reset flag after password update
        db.commit()
        return {
            "status": "1",
            "message": "Password updated successfully",
            "user_data": {
                "id": str(user.id),
                "user_name": user.user_name,
                "email": user.email,
                "is_admin": user.is_admin
            }
        }
    except Exception as e:
        db.rollback()
        return {"status": "0", "message": "Failed to update password. Please try again later", "result": {}}



@app.post("/edit_profile", tags=["USER SECTION"])
async def edit_profile(
    first_name: str = Form(None),
    last_name: str = Form(None),
    phone_number: str = Form(None),
    password: str = Form(None),
    profile_photo: UploadFile = File(None),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    try:
        user = current_user
        # Require account verification
        if not user.is_active or not user.is_email_verified:
            return {"status": "0", "message": "Account is not active or email is not verified. Please complete registration first."}
        # Phone number validation and uniqueness
        if phone_number is not None:
            if not re.match(r'^\+?\d{10,15}$', phone_number):
                return {"status": "0", "message": "Invalid phone number format. Must be 10-15 digits, can start with +."}
            existing_phone = db.query(User).filter(User.phone_number == phone_number, User.id != user.id).first()
            if existing_phone:
                return {"status": "0", "message": "Phone number already in use by another user."}
            user.phone_number = phone_number
        if first_name is not None:
            user.first_name = first_name
        if last_name is not None:
            user.last_name = last_name
        if password:
            if not validate_password(password):
                return {"status": "0", "message": "Password must be at least 8 characters long and contain at least one number and one special character (@$!%*#?&)"}
            user.hashed_password = pwd_context.hash(password)
        # Profile photo upload (optional)
        if profile_photo is not None:
            try:
                upload_dir = "static/profile_photos"
                os.makedirs(upload_dir, exist_ok=True)
                file_ext = os.path.splitext(profile_photo.filename)[1]
                file_name = f"user_{user.id}{file_ext}"
                file_path = os.path.join(upload_dir, file_name)
                if user.profile_photo and os.path.exists(user.profile_photo.replace("/static/", "static/")):
                    os.remove(user.profile_photo.replace("/static/", "static/"))
                with open(file_path, "wb") as buffer:
                    copyfileobj(profile_photo.file, buffer)
                user.profile_photo = f"/static/profile_photos/{file_name}"
            except Exception as e:
                return {"status": "0", "message": f"Failed to upload profile photo: {str(e)}"}
        db.commit()
        db.refresh(user)
        profile_photo_url = None
        if user.profile_photo:
            # Check if it's already a full URL
            if user.profile_photo.startswith('http'):
                profile_photo_url = user.profile_photo
            else:
                profile_photo_url = f"https://aitechnotech.in/xnode{user.profile_photo}"
        return {
            "status": "1",
            "message": "Profile updated successfully!",
            "result": {
                "id": str(user.id),
                "email": user.email,
                "first_name": user.first_name,
                "last_name": user.last_name,
                "phone_number": user.phone_number,
                "profile_photo": profile_photo_url
            }
        }
    except Exception as e:
        db.rollback()
        return {"status": "0", "message": f"Failed to update profile. Error: {str(e)}"}


@app.post("/login/google", tags=["USER SECTION"])
async def login_google(
    email: str = Form(...),
    token: str = Form(...),
    user_name: str = Form(None),
    db: Session = Depends(get_db)
):
    if not token or not email:
        return {"status": "0", "message": "Missing token or email."}
    user = db.query(User).filter(User.email == email).first()
    if not user:
        user = User(
            user_name=user_name or email.split('@')[0],
            email=email,
            hashed_password="",
            is_email_verified=True,
            profile_photo='https://aitechnotech.in/xnode/static/dummy.png'
        )
        db.add(user)
        db.commit()
        db.refresh(user)
    access_token_expires = timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES)
    access_token = create_access_token(
        data={"sub": email},
        expires_delta=access_token_expires
    )
    return {
        "status": "1",
        "message": "Google login successful",
        "result": {
            "id": str(user.id),
            "user_name": user.user_name,
            "email": user.email,
            "token": access_token
        }
    }

@app.post("/login/linkedin", tags=["USER SECTION"])
async def login_linkedin(
    email: str = Form(...),
    token: str = Form(...),
    user_name: str = Form(None),
    db: Session = Depends(get_db)
):
    if not token or not email:
        return {"status": "0", "message": "Missing token or email."}
    user = db.query(User).filter(User.email == email).first()
    if not user:
        user = User(
            user_name=user_name or email.split('@')[0],
            email=email,
            hashed_password="",
            is_email_verified=True,
            profile_photo='https://aitechnotech.in/xnode/static/dummy.png'
        )
        db.add(user)
        db.commit()
        db.refresh(user)
    access_token_expires = timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES)
    access_token = create_access_token(
        data={"sub": email},
        expires_delta=access_token_expires
    )
    return {
        "status": "1",
        "message": "LinkedIn login successful",
        "result": {
            "id": str(user.id),
            "user_name": user.user_name,
            "email": user.email,
            "token": access_token
        }
    }

# @app.get("/referral-details/{user_id}", tags=["USER SECTION"])
# async def get_referral_details(
#     user_id: int,
#     db: Session = Depends(get_db)
# ):
#     try:
#         user = db.query(User).filter(User.id == user_id).first()
#         if not user:
#             return {"status": "0", "message": "User not found."}
#         referrals_made = db.query(Referral).filter(Referral.referrer_id == user_id).all()
#         referred_by = None
#         if user.referred_by:
#             referrer = db.query(User).filter(User.referral_code == user.referred_by).first()
#             if referrer:
#                 referred_by = {
#                     "id": str(referrer.id),
#                     "user_name": referrer.user_name,
#                     "email": referrer.email
#                 }
#         return {
#             "status": "1",
#             "message": "Referral details retrieved successfully",
#             "result": {
#                 "user_id": str(user.id),
#                 "referral_code": user.referral_code,
#                 "referred_by": referred_by,
#                 "referrals_made": [
#                     {
#                         "referred_id": str(ref.referred_id),
#                         "referred_user": {
#                             "user_name": ref.referred.user_name,
#                             "email": ref.referred.email
#                         },
#                         "status": ref.status,
#                         "created_at": ref.created_at.strftime("%Y-%m-%d %H:%M:%S")
#                     } for ref in referrals_made
#                 ]
#             }
#         }
#     except Exception as e:
#         return {"status": "0", "message": "Failed to retrieve referral details."}

# @app.post("/user-profile", tags=["USER SECTION"])
# async def user_profile(
#     user_name: str = Form(...),
#     email: str = Form(...),
#     password: str = Form(None),
#     date_of_birth: str = Form(None),
#     present_address: str = Form(None),
#     permanent_address: str = Form(None),
#     city: str = Form(None),
#     postal_code: str = Form(None),
#     country: str = Form(None),
#     first_name: str = Form(None),
#     last_name: str = Form(None),
#     company_name: str = Form(None),
#     role: str = Form(None),
#     profile_photo: UploadFile = File(None),
#     db: Session = Depends(get_db)
# ):
#     try:
#         user = db.query(User).filter(User.email == email).first()
#         if not user:
#             return {"status": "0", "message": "User not found."}
#         user.user_name = user_name
#         if password:
#             if not validate_password(password):
#                 return {"status": "0", "message": "Password must be at least 8 characters long and contain at least one number and one special character (@$!%*#?&)"}
#             user.hashed_password = pwd_context.hash(password)
#         user.first_name = first_name
#         user.last_name = last_name
#         user.company_name = company_name
#         user.role = role
#         if date_of_birth:
#             user.date_of_birth = date_of_birth
#         if present_address:
#             user.present_address = present_address
#         if permanent_address:
#             user.permanent_address = permanent_address
#         if city:
#             user.city = city
#         if postal_code:
#             user.postal_code = postal_code
#         if country:
#             user.country = country
#         if profile_photo:
#             try:
#                 upload_dir = "static/profile_photos"
#                 os.makedirs(upload_dir, exist_ok=True)
#                 file_ext = os.path.splitext(profile_photo.filename)[1]
#                 file_name = f"user_{user.id}{file_ext}"
#                 file_path = os.path.join(upload_dir, file_name)
#                 if user.profile_photo and os.path.exists(user.profile_photo.replace("/static/", "static/")):
#                     os.remove(user.profile_photo.replace("/static/", "static/"))
#                 with open(file_path, "wb") as buffer:
#                     copyfileobj(profile_photo.file, buffer)
#                 user.profile_photo = f"/static/profile_photos/{file_name}"
#             except Exception as e:
#                 return {"status": "0", "message": f"Failed to upload profile photo: {str(e)}"}
#         db.commit()
#         db.refresh(user)
#         profile_photo_url = None
#         if user.profile_photo:
#             # Use production domain for profile photos
#             profile_photo_url = f"https://aitechnotech.in/xnode{user.profile_photo}"
#         return {
#             "status": "1",
#             "message": "Profile updated successfully!",
#             "result": {
#                 "id": str(user.id),
#                 "user_name": user.user_name,
#                 "email": user.email,
#                 "first_name": user.first_name,
#                 "last_name": user.last_name,
#                 "company_name": user.company_name,
#                 "role": user.role,
#                 "date_of_birth": getattr(user, 'date_of_birth', None),
#                 "present_address": getattr(user, 'present_address', None),
#                 "permanent_address": getattr(user, 'permanent_address', None),
#                 "city": getattr(user, 'city', None),
#                 "postal_code": getattr(user, 'postal_code', None),
#                 "country": getattr(user, 'country', None),
#                 "profile_photo": profile_photo_url
#             }
#         }
#     except Exception as e:
#         db.rollback()
#         return {"status": "0", "message": f"Failed to update profile. Error: {str(e)}"}

# iDenfy v2 API constants (these are used by generate_idenfy_v2_token function)
MY_API_KEY = 'KdlEcGOz6dm'
MY_API_SECRET = 'npPCzcJUBG6er4gkrDUQ'
IDENFY_GENERATE_TOKEN_URL = 'https://ivs.idenfy.com/api/v2/token'
IDENFY_REDIRECT_URL = 'https://ivs.idenfy.com/api/v2/redirect'

# Remove the old create_idenfy_session function and its usage

# Update the /profile_kyc endpoint to use v2 token generation
@app.post("/profile_kyc", tags=["USER SECTION"])
async def profile_kyc(
    name: str = Form(...),
    surname: str = Form(...),
    country: str = Form(...),
    nationality: str = Form(...),
    address: str = Form(...),
    gender: str = Form(...),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    try:
        user = current_user
        # Require account verification
        if not user.is_active or not user.is_email_verified:
            return {"status": "0", "message": "Account is not active or email is not verified. Please complete registration first."}
        user.first_name = name
        user.last_name = surname
        user.country = country
        user.nationality = nationality
        user.address = address
        user.gender = gender
        user.kyc_status = "pending"  # Set status to pending
        db.commit()
        db.refresh(user)
        # Call iDenfy API v2 for KYC session
        try:
            idenfy_result = generate_idenfy_v2_token(user.id, user.first_name, user.last_name)
        except Exception as e:
            return {"status": "0", "message": f"Failed to create iDenfy KYC session: {str(e)}"}
        session_token = idenfy_result.get("authToken")
        return {
            "status": "1",
            "message": "KYC profile updated successfully!",
            "idenfy": {
                "authToken": session_token,
                "clientId": str(user.id)
            },
            "result": {
                "id": str(user.id),
                "email": user.email,
                "first_name": user.first_name,
                "last_name": user.last_name,
                "country": user.country,
                "nationality": user.nationality,
                "address": user.address,
                "gender": user.gender,
                "kyc_status": user.kyc_status
            }
        }
    except Exception as e:
        db.rollback()
        return {"status": "0", "message": f"Failed to update KYC profile. Error: {str(e)}"}

@app.get("/get_user_profile", tags=["USER SECTION"])
async def get_user_profile(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    try:
        # Fetch the latest user data from database to ensure we have the most recent KYC status
        user = db.query(User).filter(User.id == current_user.id).first()
        if not user:
            return {"status": "0", "message": "User not found."}
        
        if not user.is_active or not user.is_email_verified:
            return {"status": "0", "message": "Account is not active or email is not verified. Please complete registration first."}
        
        profile_photo_url = None
        if user.profile_photo:
            # Check if it's already a full URL
            if user.profile_photo.startswith('http'):
                profile_photo_url = user.profile_photo
            else:
                profile_photo_url = f"https://aitechnotech.in/xnode{user.profile_photo}"
        
        # Get latest node purchase for the user
        latest_node = None
        if hasattr(user, 'nodes') and user.nodes:
            latest_node = sorted(user.nodes, key=lambda n: n.purchased_at, reverse=True)[0]
        
        # Set status based on node purchase
        node_status = "Active" if latest_node else "Inactive"
        
        # Check KYC status - the webhook should have already updated this field
        is_kyc_verified = user.kyc_status == "approved"
        
        return {
            "status": "1",
            "message": "User profile retrieved successfully",
            "result": {
                "id": str(user.id),
                "user_name": user.user_name,
                "email": user.email,
                "first_name": user.first_name,
                "last_name": user.last_name,
                "phone_number": user.phone_number,
                "country": user.country,
                "nationality": user.nationality,
                "address": user.address,
                "gender": user.gender,
                "profile_photo": profile_photo_url,
                "is_email_verified": user.is_email_verified,
                "is_active": user.is_active,
                "created_at": user.created_at.strftime("%Y-%m-%d %H:%M:%S") if user.created_at else None,
                "referral_code": user.referral_code,
                "node_id": latest_node.node_id if latest_node else None,
                "payment_id": latest_node.payment_id if latest_node else None,
                "status": node_status,
                "wallet": getattr(user, 'wallet_address', None),
                "is_kyc_verified": is_kyc_verified,
                "kyc_status": user.kyc_status  # Also return the raw KYC status for debugging
            }
        }
    except Exception as e:
        print(f"Error retrieving user profile: {str(e)}")
        return {"status": "0", "message": "Failed to retrieve user profile."}

@app.get("/my-nodes", tags=["USER SECTION"])
async def get_my_nodes(current_user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    """Simplified and robust my-nodes endpoint that shows all user orders"""
    try:
        # Simple node plan mapping
        node_plan_info = {
            1: {"name": "Basic Node", "price_display": "$2"},
            2: {"name": "Pro Node", "price_display": "$4"},
            3: {"name": "Flexi Plan", "price_display": "$1"}
        }
        
        # Get all payments for this user
        payments = db.query(Payment).filter(Payment.user_id == current_user.id).all()
        
        # Get existing UserNode records
        existing_nodes = db.query(UserNode).filter(UserNode.user_id == current_user.id).all()
        existing_payment_ids = {node.payment_id for node in existing_nodes}
        
        # Create UserNode records for payments that don't have them
        for payment in payments:
            payment_id = payment.nowpayments_payment_id or payment.order_id
            
            if payment_id not in existing_payment_ids:
                # Determine node_id
                node_id = payment.node_id
                if node_id is None:
                    # Infer from amount using helper function
                    node_id = get_node_id_from_amount(payment.amount)
                
                # Determine status
                if payment.payment_status in ["confirmed", "finished", "success"]:
                    status = "Pending"  # Admin will activate
                elif payment.payment_status == "waiting":
                    status = "Pending"
                elif payment.payment_status == "failed":
                    status = "Failed"
                elif payment.payment_status == "cancelled":
                    status = "Cancelled"
                elif payment.payment_status == "expired":
                    status = "Expired"
                else:
                    status = payment.payment_status.title()
                
                # Create UserNode
                user_node = UserNode(
                    user_id=current_user.id,
                    node_id=node_id,
                    payment_id=payment_id,
                    status=status,
                    order_total=f"${payment.amount}",
                    purchase_date=payment.created_at
                )
                db.add(user_node)
        
        db.commit()
        
        # Get all UserNode records (including newly created ones)
        user_nodes = db.query(UserNode).filter(UserNode.user_id == current_user.id).all()
        
        # Build result
        result = []
        for node in user_nodes:
            # Get plan info
            if node.node_id == 0:
                plan_name = "Custom Node"
                price_display = node.order_total or "N/A"
            else:
                plan_info = node_plan_info.get(node.node_id, {"name": f"Node {node.node_id}", "price_display": "N/A"})
                plan_name = plan_info["name"]
                price_display = plan_info["price_display"]
            
            # Get order_id from payment
            payment = db.query(Payment).filter(
                (Payment.nowpayments_payment_id == node.payment_id) |
                (Payment.order_id == node.payment_id)
            ).first()
            
            order_id = payment.order_id if payment else node.payment_id
            
            result.append({
                "server_plan": plan_name,
                "purchase_date": node.purchase_date.strftime("%d/%m/%Y") if node.purchase_date else None,
                "payment_id": order_id,
                "order_total": price_display,
                "weekly_earning": None,
                "status": node.status
            })
        
        return {"status": "1", "nodes": result}
        
    except Exception as e:
        logger.error(f"Error in get_my_nodes for user {current_user.id}: {str(e)}")
        import traceback
        logger.error(f"Full traceback: {traceback.format_exc()}")
        return {"status": "0", "message": f"Failed to fetch nodes: {str(e)}"}

# # Admin endpoints
# @app.post("/admin/login", response_model=AdminResponse, tags=["Admin"])
# async def admin_login(
#     login_data: AdminLogin,
#     db: Session = Depends(get_db)
# ):
#     """
#     Admin login endpoint.
#     Validates admin credentials and returns admin details if successful.
#     """
#     try:
#         # Find admin by email
#         admin = db.query(Admin).filter(Admin.email == login_data.email).first()
#         if not admin:
#             raise HTTPException(
#                 status_code=status.HTTP_401_UNAUTHORIZED,
#                 detail="Invalid email or password"
#             )

#         # Verify password
#         if admin.password != login_data.password:  # In production, use proper password hashing
#             raise HTTPException(
#                 status_code=status.HTTP_401_UNAUTHORIZED,
#                 detail="Invalid email or password"
#             )

#         return admin

#     except HTTPException as he:
#         raise he
#     except Exception as e:
#         logger.error(f"Unexpected error during admin login: {str(e)}")
#         raise HTTPException(
#             status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
#             detail="An unexpected error occurred during login"
#         )

# def create_default_admin(db: Session):
#     """Create default admin user if it doesn't exist"""
#     try:
#         # Check if default admin exists
#         default_admin = db.query(Admin).filter(Admin.email == "admin@gmail.com").first()
#         if not default_admin:
#             # Create default admin
#             default_admin = Admin(
#                 email="admin@gmail.com",
#                 password="Admin@123"  # In production, use proper password hashing
#             )
#             db.add(default_admin)
#             db.commit()
#             logger.info("Default admin user created successfully")
#     except Exception as e:
#         db.rollback()
#         logger.error(f"Failed to create default admin: {str(e)}")
#         raise

@app.get("/node_plans", tags=["Plans"])
async def get_node_plans():
    plans = [
        {
            "node_id": 1,
            "tag": "NEW RELEASE",
            "title": "Basic Node",
            "subtitle": "Ideal for starters",
            "features": [
                "Earn $10/week",
                "Start with $2",
                "24/7 Network uptime",
                "Full platform protection",
                "Auto payout system"
            ],
            "price": 2,
            "price_display": "$2",
            "image": "https://aitechnotech.in/xnode/static/card-1.png"
        },
        {
            "node_id": 2,
            "tag": None,
            "title": "Pro Node",
            "subtitle": "Best value & faster returns",
            "features": [
                "Earn $30/week",
                "Start with $4",
                "Zero downtime nodes",
                "AI-powered monitoring",
                "Auto payout enabled"
            ],
            "price": 4,
            "price_display": "$4",
            "image": "https://aitechnotech.in/xnode/static/card-2.png"
        },
        {
            "node_id": 3,
            "tag": "FLEXI PAY",
            "title": "Flexi Plan",
            "subtitle": "Pay over time",
            "features": [
                "Earn $5/week after full payment",
                "Available in monthly blocks",
                "Easy upgrade to Pro Node",
                "Auto smart scheduling",
                "Starting from just $0.3"
            ],
            "price": 1,
            "price_display": "$1",
            "image": "https://aitechnotech.in/xnode/static/card-3.png"
        }
    ]
    return {"status": "1", "plans": plans}

# iDenfy v2 API constants
MY_API_KEY = 'KdlEcGOz6dm'
MY_API_SECRET = 'npPCzcJUBG6er4gkrDUQ'
IDENFY_GENERATE_TOKEN_URL = 'https://ivs.idenfy.com/api/v2/token'
IDENFY_REDIRECT_URL = 'https://ivs.idenfy.com/api/v2/redirect'


def generate_idenfy_v2_token(client_id: str, first_name: str, last_name: str):
    payload = {
        "clientId": str(client_id),
        "firstName": first_name,
        "lastName": last_name
    }
    response = requests.post(
        IDENFY_GENERATE_TOKEN_URL,
        json=payload,
        auth=HTTPBasicAuth(MY_API_KEY, MY_API_SECRET)
    )
    response.raise_for_status()
    return response.json()  # Should contain 'authToken' and other info

# NOWPayments API functions
def get_nowpayments_headers():
    """Get headers for NOWPayments API requests"""
    return {
        "x-api-key": NOWPAYMENTS_API_KEY,
        "Content-Type": "application/json"
    }

def get_available_currencies():
    """Get list of available currencies from NOWPayments"""
    try:
        response = requests.get(
            f"{NOWPAYMENTS_BASE_URL}/currencies",
            headers=get_nowpayments_headers(),
            timeout=10
        )
        response.raise_for_status()
        currencies = response.json()
        logger.info(f"Available currencies: {currencies}")
        return currencies
    except Exception as e:
        logger.error(f"Failed to get available currencies: {str(e)}")
        # Return a default list of common currencies if API fails
        return {
            "currencies": [
                "btc", "eth", "usdterc20", "usdc", "doge", "ltc", "bch", 
                "xrp", "ada", "dot", "link", "uni", "matic", "sol", "avax"
            ]
        }

def create_nowpayments_payment(amount: float, currency: str, order_id: str, order_description: str, ipn_callback_url: str = None):
    """Create a payment using NOWPayments API according to official documentation"""
    try:
        # Validate input parameters
        if amount <= 0:
            raise ValueError("Amount must be greater than 0")
        
        if not currency:
            raise ValueError("Currency is required")
        
        if not order_id:
            raise ValueError("Order ID is required")
        
        if not order_description:
            raise ValueError("Order description is required")
        
        # Check if currency is supported by NOWPayments
        try:
            available_currencies = get_available_currencies()
            supported_currencies = available_currencies.get("currencies", [])
            logger.info(f"Supported currencies: {supported_currencies}")
            
            # Normalize currency for comparison
            normalized_currency = currency.lower().strip()
            
            # Check if the currency is supported
            if normalized_currency not in supported_currencies:
                logger.warning(f"Currency '{normalized_currency}' not found in supported currencies. Using anyway...")
        except Exception as e:
            logger.warning(f"Could not verify currency support: {str(e)}")
        
        # Set up IPN callback URL - replace with your actual domain
        if not ipn_callback_url:
            ipn_callback_url = "https://aitechnotech.in/xnode/nowpayments-ipn"
        
        # NOWPayments API payload according to official documentation
        # The key issue is that we need to provide the correct currency format
        # and ensure all required fields are present
        
        # Normalize currency format
        normalized_currency = currency.lower().strip()
        
        # Handle common currency variations
        currency_mapping = {
            "btc": "btc",
            "bitcoin": "btc",
            "eth": "eth",
            "ethereum": "eth",
            "usdt": "usdterc20",
            "usdterc20": "usdterc20",
            "usdt_erc20": "usdterc20",
            "usdc": "usdc",
            "doge": "doge",
            "ltc": "ltc",
            "litecoin": "ltc",
            "bch": "bch",
            "bitcoin_cash": "bch",
            "xrp": "xrp",
            "ripple": "xrp",
            "ada": "ada",
            "cardano": "ada",
            "dot": "dot",
            "polkadot": "dot",
            "link": "link",
            "chainlink": "link",
            "uni": "uni",
            "uniswap": "uni",
            "matic": "matic",
            "polygon": "matic",
            "sol": "sol",
            "solana": "sol",
            "avax": "avax",
            "avalanche": "avax",
            "atom": "atom",
            "cosmos": "atom",
            "near": "near",
            "algo": "algo",
            "algorand": "algo",
            "vet": "vet",
            "vechain": "vet",
            "icp": "icp",
            "internet_computer": "icp",
            "fil": "fil",
            "filecoin": "fil",
            "trx": "trx",
            "tron": "trx",
            "etc": "etc",
            "ethereum_classic": "etc",
            "xlm": "xlm",
            "stellar": "xlm",
            "hbar": "hbar",
            "hedera": "hbar",
            "eos": "eos",
            "neo": "neo",
            "xmr": "xmr",
            "monero": "xmr",
            "dash": "dash",
            "zec": "zec",
            "zcash": "zec",
            "waves": "waves",
            "xtz": "xtz",
            "tezos": "xtz",
            "aave": "aave",
            "sushi": "sushi",
            "sushiswap": "sushi",
            "comp": "comp",
            "compound": "comp",
            "yfi": "yfi",
            "yearn": "yfi",
            "mkr": "mkr",
            "maker": "mkr",
            "snx": "snx",
            "synthetix": "snx",
            "bal": "bal",
            "balancer": "bal",
            "crv": "crv",
            "curve": "crv",
            "1inch": "1inch",
            "one_inch": "1inch",
            "enj": "enj",
            "enjin": "enj",
            "mana": "mana",
            "decentraland": "mana",
            "sand": "sand",
            "sandbox": "sand",
            "axs": "axs",
            "axie": "axs",
            "gala": "gala",
            "chz": "chz",
            "chiliz": "chz",
            "hot": "hot",
            "holochain": "hot",
            "bat": "bat",
            "basic_attention": "bat",
            "zrx": "zrx",
            "0x": "zrx",
            "rep": "rep",
            "augur": "rep",
            "knc": "knc",
            "kyber": "knc",
            "omg": "omg",
            "omisego": "omg",
            "zil": "zil",
            "zilliqa": "zil",
            "qtum": "qtum",
            "nano": "nano",
            "iota": "iota",
            "icx": "icx",
            "icon": "icx",
            "ont": "ont",
            "ontology": "ont",
            "vet": "vet",
            "vechain": "vet",
            "theta": "theta",
            "ftm": "ftm",
            "fantom": "ftm",
            "celo": "celo",
            "cake": "cake",
            "pancakeswap": "cake",
            "safemoon": "safemoon",
            "shib": "shib",
            "shiba": "shib",
            "doge": "doge",
            "dogecoin": "doge"
        }
        
        # Map the currency to the correct format
        pay_currency = currency_mapping.get(normalized_currency, normalized_currency)
        
        # NOWPayments API payload - use invoice format
        payload = {
            "price_amount": max(float(amount), 1.0),
            "price_currency": "usd",
            "order_id": str(order_id),
            "order_description": str(order_description),
            "ipn_callback_url": ipn_callback_url,
            "success_url": "https://xnodetesting.netlify.app/my-nodes",
            "cancel_url": "https://xnodetesting.netlify.app/my-nodes"
        }
        
        # Add customer_email if available (optional but recommended)
        # payload["customer_email"] = "customer@example.com"  # Uncomment if you have customer email
        
        # Log the request for debugging
        logger.info(f"NOWPayments API Request: {payload}")
        logger.info(f"NOWPayments API Headers: {get_nowpayments_headers()}")
        
        response = requests.post(
            f"{NOWPAYMENTS_BASE_URL}/invoice",
            json=payload,
            headers=get_nowpayments_headers(),
            timeout=30  # Add timeout to prevent hanging requests
        )
        
        # Log the response for debugging
        logger.info(f"NOWPayments API Response Status: {response.status_code}")
        logger.info(f"NOWPayments API Response: {response.text}")
        
        # Additional logging for debugging
        logger.info(f"NOWPayments API URL: {NOWPAYMENTS_BASE_URL}/payment")
        logger.info(f"NOWPayments API Key: {NOWPAYMENTS_API_KEY[:10]}...")
        
        if response.status_code not in [200, 201]:  # Both 200 and 201 are success codes
            logger.error(f"NOWPayments API Error: {response.status_code} - {response.text}")
            raise Exception(f"NOWPayments API Error: {response.status_code} - {response.text}")
        
        response_data = response.json()
        
        # Log the full response for debugging
        logger.info(f"Full NOWPayments response: {response_data}")
        
        # Check for different possible ID fields
        payment_id = None
        if response_data.get("invoice_id"):
            payment_id = response_data["invoice_id"]
        elif response_data.get("payment_id"):
            payment_id = response_data["payment_id"]
        elif response_data.get("id"):
            payment_id = response_data["id"]
        
        if not payment_id:
            logger.error(f"NOWPayments response missing any ID field: {response_data}")
            raise Exception("NOWPayments response missing any ID field")
        
        # Construct the payment URL
        payment_url = f"https://nowpayments.io/payment?iid={payment_id}"
        response_data["payment_url"] = payment_url
        response_data["payment_id"] = payment_id
        logger.info(f"Constructed payment URL: {payment_url}")
        
        logger.info(f"Successfully created NOWPayments payment: {response_data.get('payment_id')}")
        return response_data
    except Exception as e:
        logger.error(f"Failed to create NOWPayments payment: {str(e)}")
        raise

def get_payment_status(payment_id: str):
    """Get payment status from NOWPayments"""
    try:
        response = requests.get(
            f"{NOWPAYMENTS_BASE_URL}/payment/{payment_id}",
            headers=get_nowpayments_headers()
        )
        response.raise_for_status()
        return response.json()
    except Exception as e:
        logger.error(f"Failed to get payment status: {str(e)}")
        raise

def verify_ipn_signature(request_data: str, signature: str) -> bool:
    """Verify IPN signature from NOWPayments"""
    try:
        # Create HMAC signature
        expected_signature = hmac.new(
            NOWPAYMENTS_IPN_SECRET.encode('utf-8'),
            request_data.encode('utf-8'),
            hashlib.sha512
        ).hexdigest()
        
        return hmac.compare_digest(expected_signature, signature)
    except Exception as e:
        logger.error(f"Failed to verify IPN signature: {str(e)}")
        return False


from fastapi import Form

@app.post("/contact-us", tags=["Contact"])
async def contact_us(
    full_name: str = Form(...),
    email: str = Form(...),
    details: str = Form(...),
    db: Session = Depends(get_db)
):
    if not full_name.strip():
        return {"status": "0", "message": "Full Name is required."}
    if not validate_email(email):
        return {"status": "0", "message": "Invalid email address."}
    if not details.strip():
        return {"status": "0", "message": "Details are required."}
    
    logger.info(f"Contact Us submission: {full_name} <{email}>: {details}")
    
    try:
        # Store contact form in database
        contact = Contact(
            full_name=full_name,
            email=email,
            details=details
        )
        db.add(contact)
        db.commit()
        
        # Create notification for admin
        create_notification(
            db=db,
            notification_type="support_message",
            title="New Support Message",
            message=f"User {full_name} ({email}) sent a support message: {details[:100]}..."
        )
        
        # Send email to owner
        send_contact_email_to_owner(full_name, email, details)
        
        return {
            "status": "1", 
            "message": "Your message has been received. Thank you for contacting us!",
            "contact_id": contact.id
        }
    except Exception as e:
        db.rollback()
        return {"status": "0", "message": f"Failed to submit contact form. Error: {str(e)}"}

@app.post("/change-password", tags=["USER SECTION"])
async def change_password(
    old_password: str = Form(...),
    new_password: str = Form(...),
    confirm_new_password: str = Form(...),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    user = current_user
    # Check old password
    if not pwd_context.verify(old_password, user.hashed_password):
        return {"status": "0", "message": "Old password is incorrect."}
    # Check new password and confirm match
    if new_password != confirm_new_password:
        return {"status": "0", "message": "New passwords do not match."}
    # Check new password is not same as old
    if pwd_context.verify(new_password, user.hashed_password):
        return {"status": "0", "message": "New password cannot be the same as the old password."}
    # Validate new password
    if not validate_password(new_password):
        return {"status": "0", "message": "Password must be at least 8 characters long and contain at least one number and one special character (@$!%*#?&)"}
    # Update password
    user.hashed_password = pwd_context.hash(new_password)
    db.commit()
    return {"status": "1", "message": "Password changed successfully."}

@app.post("/connect-wallet", tags=["USER SECTION"])
async def connect_wallet(
    wallet: str = Form(...),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    try:
        user = current_user
        # Require account verification
        if not user.is_active or not user.is_email_verified:
            return {"status": "0", "message": "Account is not active or email is not verified. Please complete registration first."}
        # If the user already has a wallet address, do not allow overwrite
        if user.wallet_address:
            return {"status": "0", "message": "Wallet address already exists"}
        # Check if wallet address is already in use by another user
        existing_wallet = db.query(User).filter(User.wallet_address == wallet, User.id != user.id).first()
        if existing_wallet:
            return {"status": "0", "message": "Wallet address already in use by another user."}
        # Update wallet address
        user.wallet_address = wallet
        db.commit()
        db.refresh(user)
        return {
            "status": "1",
            "message": "Wallet address entered successfully",
            "result": {
                "id": str(user.id),
                "email": user.email,
                "wallet": user.wallet_address
            }
        }
    except Exception as e:
        db.rollback()
        return {"status": "0", "message": f"Failed to connect wallet. Error: {str(e)}"}

# NOWPayments API Endpoints according to official documentation
# https://documenter.getpostman.com/view/7907941/2s93JusNJt#f5e4e645-dce2-4b06-b2ca-2a29aaa5e845

class CreatePaymentRequest(BaseModel):
    node_id: Optional[int] = Field(None, description="Node ID for node purchase")
    price_amount: float = Field(..., description="Payment amount")
    price_currency: str = Field(default="usd", description="Price currency (default: usd)")
    pay_currency: str = Field(..., description="Cryptocurrency to pay with")
    ipn_callback_url: str = Field(default="https://aitechnotech.in/xnode/nowpayments-ipn", description="IPN callback URL (default: https://aitechnotech.in/xnode/nowpayments-ipn)")
    order_id: Optional[str] = Field(None, description="Unique order ID (auto-generated if not provided)")
    order_description: str = Field(..., description="Order description")

class CreateInvoiceRequest(BaseModel):
    price_amount: float = Field(..., description="Invoice amount")
    price_currency: str = Field(default="usd", description="Price currency (default: usd)")
    pay_currency: str = Field(..., description="Cryptocurrency to pay with")
    ipn_callback_url: str = Field(default="https://aitechnotech.in/xnode/nowpayments-ipn", description="IPN callback URL (default: https://aitechnotech.in/xnode/nowpayments-ipn)")
    order_id: Optional[str] = Field(None, description="Unique order ID (auto-generated if not provided)")
    order_description: str = Field(..., description="Order description")

class CreatePaymentByInvoiceRequest(BaseModel):
    invoice_id: str = Field(..., description="Invoice ID to create payment for")

class PaymentEstimateRequest(BaseModel):
    amount: float = Field(..., description="Amount to estimate")
    currency_from: str = Field(..., description="Source currency")
    currency_to: str = Field(..., description="Target currency")

class UpdatePaymentEstimateRequest(BaseModel):
    payment_id: str = Field(..., description="Payment ID to update estimate for")
    amount: float = Field(..., description="New amount")
    currency_from: str = Field(..., description="Source currency")
    currency_to: str = Field(..., description="Target currency")

@app.post("/nowpayments/create-payment", tags=["NOWPayments API"])
async def create_payment_nowpayments(
    payment_data: CreatePaymentRequest = Body(...),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Create a payment using NOWPayments API
    According to: https://documenter.getpostman.com/view/7907941/2s93JusNJt#f5e4e645-dce2-4b06-b2ca-2a29aaa5e845
    """
    try:
        # KYC Verification Check - Only allow payment creation if KYC is approved
        if current_user.kyc_status != "approved":
            return {"status": "0", "message": "KYC verification is required to create payments. Please complete your KYC verification first."}
        
        # Validate input data
        if payment_data.price_amount <= 0:
            return {"status": "0", "message": "Price amount must be greater than 0"}
        
        if not payment_data.pay_currency:
            return {"status": "0", "message": "Pay currency is required"}
        
        if not payment_data.order_description:
            return {"status": "0", "message": "Order description is required"}
        
        # Generate unique order ID if not provided or if it already exists
        order_id = payment_data.order_id
        if not order_id:
            # Generate unique order ID with timestamp and random number
            timestamp = int(datetime.utcnow().timestamp())
            random_num = random.randint(100000, 999999)
            order_id = f"XNODE-{current_user.id}-{timestamp}-{random_num}"
        else:
            # Check if order_id already exists
            existing_payment = db.query(Payment).filter(Payment.order_id == order_id).first()
            if existing_payment:
                # Generate a new unique order ID with timestamp
                timestamp = int(datetime.utcnow().timestamp())
                random_num = random.randint(100000, 999999)
                order_id = f"{payment_data.order_id}-{timestamp}-{random_num}"
        
        # Create payment with NOWPayments
        nowpayments_response = create_nowpayments_payment(
            amount=payment_data.price_amount,
            currency=payment_data.pay_currency,
            order_id=order_id,
            order_description=payment_data.order_description,
            ipn_callback_url=payment_data.ipn_callback_url
        )
        
        # Validate NOWPayments response
        if not nowpayments_response.get("payment_id"):
            logger.error(f"NOWPayments response missing payment_id: {nowpayments_response}")
            return {"status": "0", "message": "Failed to create payment: Missing payment ID from NOWPayments"}
        
        # Store payment in database
        payment = Payment(
            user_id=current_user.id,
            node_id=payment_data.node_id,
            nowpayments_payment_id=nowpayments_response.get("payment_id"),
            order_id=order_id,
            amount=payment_data.price_amount,
            currency=payment_data.price_currency.upper(),
            pay_currency=payment_data.pay_currency,
            payment_status=nowpayments_response.get("payment_status", "waiting"),
            payment_url=nowpayments_response.get("payment_url"),
            nowpayments_response=json.dumps(nowpayments_response)
        )
        
        # Set expiration time (1 hour from now)
        payment.expires_at = datetime.utcnow() + timedelta(hours=1)
        
        db.add(payment)
        db.commit()
        db.refresh(payment)
        
        # Ensure purchased node appears in user's my-nodes as Pending (admin-managed activation)
        try:
            if payment_data.node_id is not None:
                existing_node = db.query(UserNode).filter(
                    UserNode.payment_id == nowpayments_response.get("payment_id")
                ).first()
                if not existing_node:
                    user_node = UserNode(
                        user_id=current_user.id,
                        node_id=payment_data.node_id,
                        payment_id=nowpayments_response.get("payment_id"),
                        status="Pending",
                        order_total=f"${payment_data.price_amount}",
                        purchase_date=datetime.utcnow()
                    )
                    db.add(user_node)
                    db.commit()
        except Exception as node_err:
            # Do not fail payment creation if node record creation fails; log instead
            logger.error(f"Failed to create pending user node for payment {nowpayments_response.get('payment_id')}: {str(node_err)}")

        # Log successful payment creation
        logger.info(f"Payment created successfully: {nowpayments_response.get('payment_id')} for user {current_user.id}")
        
        return {
            "status": "1",
            "message": "Payment created successfully",
            "result": nowpayments_response
        }
        
    except Exception as e:
        db.rollback()
        logger.error(f"Failed to create payment: {str(e)}")
        return {"status": "0", "message": f"Failed to create payment. Error: {str(e)}"}

@app.post("/nowpayments/create-invoice", tags=["NOWPayments API"])
async def create_invoice_nowpayments(
    invoice_data: CreateInvoiceRequest = Body(...),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Create an invoice using NOWPayments API
    According to: https://documenter.getpostman.com/view/7907941/2s93JusNJt#f5e4e645-dce2-4b06-b2ca-2a29aaa5e845
    """
    try:
        # KYC Verification Check - Only allow invoice creation if KYC is approved
        if current_user.kyc_status != "approved":
            return {"status": "0", "message": "KYC verification is required to create invoices. Please complete your KYC verification first."}
        
        # Generate unique order ID for invoice if not provided
        order_id = invoice_data.order_id
        if not order_id:
            # Generate unique order ID with timestamp and random number
            timestamp = int(datetime.utcnow().timestamp())
            random_num = random.randint(100000, 999999)
            order_id = f"INVOICE-{current_user.id}-{timestamp}-{random_num}"
        else:
            # Check if order_id already exists
            existing_payment = db.query(Payment).filter(Payment.order_id == order_id).first()
            if existing_payment:
                # Generate a new unique order ID with timestamp
                timestamp = int(datetime.utcnow().timestamp())
                random_num = random.randint(100000, 999999)
                order_id = f"{invoice_data.order_id}-{timestamp}-{random_num}"
        
        # Create invoice with NOWPayments
        payload = {
            "price_amount": invoice_data.price_amount,
            "price_currency": invoice_data.price_currency,
            "pay_currency": invoice_data.pay_currency,
            "ipn_callback_url": invoice_data.ipn_callback_url,
            "order_id": order_id,
            "order_description": invoice_data.order_description
        }
        
        response = requests.post(
            f"{NOWPAYMENTS_BASE_URL}/invoice",
            json=payload,
            headers=get_nowpayments_headers()
        )
        
        if response.status_code not in [200, 201]:
            raise Exception(f"NOWPayments API Error: {response.status_code} - {response.text}")
        
        invoice_response = response.json()
        
        return {
            "status": "1",
            "message": "Invoice created successfully",
            "result": invoice_response
        }
        
    except Exception as e:
        logger.error(f"Failed to create invoice: {str(e)}")
        return {"status": "0", "message": f"Failed to create invoice. Error: {str(e)}"}

@app.post("/nowpayments/create-payment-by-invoice", tags=["NOWPayments API"])
async def create_payment_by_invoice_nowpayments(
    payment_data: CreatePaymentByInvoiceRequest = Body(...),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Create a payment by invoice using NOWPayments API
    According to: https://documenter.getpostman.com/view/7907941/2s93JusNJt#f5e4e645-dce2-4b06-b2ca-2a29aaa5e845
    """
    try:
        # KYC Verification Check - Only allow payment creation if KYC is approved
        if current_user.kyc_status != "approved":
            return {"status": "0", "message": "KYC verification is required to create payments. Please complete your KYC verification first."}
        
        # Create payment by invoice with NOWPayments
        payload = {
            "invoice_id": payment_data.invoice_id
        }
        
        response = requests.post(
            f"{NOWPAYMENTS_BASE_URL}/payment/invoice",
            json=payload,
            headers=get_nowpayments_headers()
        )
        
        if response.status_code not in [200, 201]:
            raise Exception(f"NOWPayments API Error: {response.status_code} - {response.text}")
        
        payment_response = response.json()
        
        # Store payment in database
        payment = Payment(
            user_id=current_user.id,
            nowpayments_payment_id=payment_response.get("payment_id"),
            order_id=payment_response.get("order_id", f"INVOICE-{payment_data.invoice_id}"),
            amount=payment_response.get("price_amount", 0),
            currency=payment_response.get("price_currency", "USD").upper(),
            pay_currency=payment_response.get("pay_currency"),
            payment_status=payment_response.get("payment_status", "waiting"),
            payment_url=payment_response.get("payment_url"),
            nowpayments_response=json.dumps(payment_response)
        )
        
        db.add(payment)
        db.commit()
        db.refresh(payment)
        
        return {
            "status": "1",
            "message": "Payment by invoice created successfully",
            "result": payment_response
        }
        
    except Exception as e:
        db.rollback()
        logger.error(f"Failed to create payment by invoice: {str(e)}")
        return {"status": "0", "message": f"Failed to create payment by invoice. Error: {str(e)}"}

@app.post("/nowpayments/payment-estimate", tags=["NOWPayments API"])
async def get_payment_estimate(
    estimate_data: PaymentEstimateRequest = Body(...)
):
    """
    Get payment estimate from NOWPayments API
    According to: https://documenter.getpostman.com/view/7907941/2s93JusNJt#f5e4e645-dce2-4b06-b2ca-2a29aaa5e845
    """
    try:
        payload = {
            "amount": estimate_data.amount,
            "currency_from": estimate_data.currency_from,
            "currency_to": estimate_data.currency_to
        }
        
        response = requests.post(
            f"{NOWPAYMENTS_BASE_URL}/payment/estimate",
            json=payload,
            headers=get_nowpayments_headers()
        )
        
        if response.status_code not in [200, 201]:
            raise Exception(f"NOWPayments API Error: {response.status_code} - {response.text}")
        
        return {
            "status": "1",
            "message": "Payment estimate retrieved successfully",
            "result": response.json()
        }
        
    except Exception as e:
        logger.error(f"Failed to get payment estimate: {str(e)}")
        return {"status": "0", "message": f"Failed to get payment estimate. Error: {str(e)}"}

@app.post("/nowpayments/update-payment-estimate", tags=["NOWPayments API"])
async def update_payment_estimate(
    estimate_data: UpdatePaymentEstimateRequest = Body(...)
):
    """
    Update payment estimate using NOWPayments API
    According to: https://documenter.getpostman.com/view/7907941/2s93JusNJt#f5e4e645-dce2-4b06-b2ca-2a29aaa5e845
    """
    try:
        payload = {
            "amount": estimate_data.amount,
            "currency_from": estimate_data.currency_from,
            "currency_to": estimate_data.currency_to
        }
        
        response = requests.post(
            f"{NOWPAYMENTS_BASE_URL}/payment/{estimate_data.payment_id}/estimate",
            json=payload,
            headers=get_nowpayments_headers()
        )
        
        if response.status_code not in [200, 201]:
            raise Exception(f"NOWPayments API Error: {response.status_code} - {response.text}")
        
        return {
            "status": "1",
            "message": "Payment estimate updated successfully",
            "result": response.json()
        }
        
    except Exception as e:
        logger.error(f"Failed to update payment estimate: {str(e)}")
        return {"status": "0", "message": f"Failed to update payment estimate. Error: {str(e)}"}

@app.get("/nowpayments/estimated-price", tags=["NOWPayments API"])
async def get_estimated_price(
    amount: float = Query(..., description="Amount to estimate"),
    currency_from: str = Query(..., description="Source currency"),
    currency_to: str = Query(..., description="Target currency")
):
    """
    Get estimated price from NOWPayments API
    According to: https://documenter.getpostman.com/view/7907941/2s93JusNJt#f5e4e645-dce2-4b06-b2ca-2a29aaa5e845
    """
    try:
        params = {
            "amount": amount,
            "currency_from": currency_from,
            "currency_to": currency_to
        }
        
        response = requests.get(
            f"{NOWPAYMENTS_BASE_URL}/payment/estimated-price",
            params=params,
            headers=get_nowpayments_headers()
        )
        
        if response.status_code not in [200, 201]:
            raise Exception(f"NOWPayments API Error: {response.status_code} - {response.text}")
        
        return {
            "status": "1",
            "message": "Estimated price retrieved successfully",
            "result": response.json()
        }
        
    except Exception as e:
        logger.error(f"Failed to get estimated price: {str(e)}")
        return {"status": "0", "message": f"Failed to get estimated price. Error: {str(e)}"}

@app.get("/nowpayments/payment-status/{payment_id}", tags=["NOWPayments API"])
async def get_payment_status_nowpayments(
    payment_id: str = Path(..., description="NOWPayments payment ID"),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Get payment status from NOWPayments API and update local database
    According to: https://documenter.getpostman.com/view/7907941/2s93JusNJt#f5e4e645-dce2-4b06-b2ca-2a29aaa5e845
    """
    try:
        # Get payment from local database
        payment = db.query(Payment).filter(
            Payment.nowpayments_payment_id == payment_id,
            Payment.user_id == current_user.id
        ).first()
        
        if not payment:
            return {"status": "0", "message": "Payment not found in local database"}
        
        # Get latest status from NOWPayments API
        response = requests.get(
            f"{NOWPAYMENTS_BASE_URL}/payment/{payment_id}",
            headers=get_nowpayments_headers()
        )
        
        if response.status_code not in [200, 201]:
            raise Exception(f"NOWPayments API Error: {response.status_code} - {response.text}")
        
        nowpayments_data = response.json()
        
        # Update local database with latest status
        payment.payment_status = nowpayments_data.get("payment_status", payment.payment_status)
        payment.nowpayments_response = json.dumps(nowpayments_data)
        payment.updated_at = datetime.utcnow()
        
        # If payment is completed, create a purchased node entry (pending activation by admin)
        if nowpayments_data.get("payment_status") in ["finished", "confirmed"] and payment.node_id:
            # Check if user node already exists
            existing_node = db.query(UserNode).filter(
                UserNode.payment_id == payment_id
            ).first()
            
            if not existing_node:
                # Create user node as pending activation (admin-managed)
                user_node = UserNode(
                    user_id=current_user.id,
                    node_id=payment.node_id,
                    payment_id=payment_id,
                    status="Pending",
                    order_total=str(payment.amount),
                    purchase_date=datetime.utcnow()
                )
                db.add(user_node)
                
                # Notify user that payment is completed and activation will be handled by admin
                create_notification(
                    db=db,
                    user_id=current_user.id,
                    notification_type="payment_completed",
                    title="Payment Completed",
                    message=f"Payment of ${payment.amount} has been completed. Your node will be activated by an admin."
                )
        
        db.commit()
        
        return {
            "status": "1",
            "message": "Payment status retrieved and updated successfully",
            "result": {
                "payment_status": payment.payment_status,
                "nowpayments_data": nowpayments_data,
                "local_payment": {
                    "id": payment.id,
                    "amount": payment.amount,
                    "currency": payment.currency,
                    "node_id": payment.node_id,
                    "created_at": payment.created_at.isoformat(),
                    "updated_at": payment.updated_at.isoformat()
                }
            }
        }
        
    except Exception as e:
        logger.error(f"Failed to get payment status: {str(e)}")
        return {"status": "0", "message": f"Failed to get payment status: {str(e)}"}

@app.get("/nowpayments/payments", tags=["NOWPayments API"])
async def get_payments_list(
    limit: int = Query(10, description="Number of payments to return"),
    page: int = Query(1, description="Page number")
):
    """
    Get list of payments from NOWPayments API
    According to: https://documenter.getpostman.com/view/7907941/2s93JusNJt#f5e4e645-dce2-4b06-b2ca-2a29aaa5e845
    """
    try:
        params = {
            "limit": limit,
            "page": page
        }
        
        response = requests.get(
            f"{NOWPAYMENTS_BASE_URL}/payment",
            params=params,
            headers=get_nowpayments_headers()
        )
        
        if response.status_code not in [200, 201]:
            raise Exception(f"NOWPayments API Error: {response.status_code} - {response.text}")
        
        return {
            "status": "1",
            "message": "Payments list retrieved successfully",
            "result": response.json()
        }
        
    except Exception as e:
        logger.error(f"Failed to get payments list: {str(e)}")
        return {"status": "0", "message": f"Failed to get payments list. Error: {str(e)}"}

@app.get("/nowpayments/redirect-to-payment/{payment_id}", tags=["NOWPayments API"])
async def redirect_to_payment_nowpayments(
    payment_id: str = Path(..., description="NOWPayments payment ID"),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Redirect to NOWPayments payment page
    """
    try:
        # Find payment in database
        payment = db.query(Payment).filter(
            Payment.nowpayments_payment_id == payment_id,
            Payment.user_id == current_user.id
        ).first()
        
        if not payment:
            return {"status": "0", "message": "Payment not found"}
        
        # Use the correct NOWPayments URL format
        payment_url = f"https://nowpayments.io/payment?iid={payment_id}"
        
        # Try to get the payment URL from NOWPayments API first
        try:
            response = requests.get(
                f"{NOWPAYMENTS_BASE_URL}/payment/{payment_id}",
                headers=get_nowpayments_headers()
            )
            if response.status_code == 200:
                payment_data = response.json()
                if payment_data.get("payment_url"):
                    payment_url = payment_data["payment_url"]
                    logger.info(f"Using payment URL from API: {payment_url}")
                else:
                    logger.info(f"Using constructed payment URL: {payment_url}")
            else:
                logger.warning(f"Could not get payment from API, using constructed URL: {payment_url}")
        except Exception as e:
            logger.error(f"Failed to get payment URL from NOWPayments: {str(e)}")
            logger.info(f"Using fallback payment URL: {payment_url}")
            
        # Also try alternative URL formats if the first one doesn't work
        alternative_urls = [
            f"https://nowpayments.io/payment?iid={payment_id}",
            f"https://ui.nowpayments.io/pay/?paymentId={payment_id}",
            f"https://pay.nowpayments.io/{payment_id}",
            f"https://nowpayments.io/payment/?iid={payment_id}",
            f"https://app.nowpayments.io/payment?iid={payment_id}"
        ]
        
        logger.info(f"Alternative payment URLs: {alternative_urls}")
        
        # Update the database with the constructed URL
        payment.payment_url = payment_url
        db.commit()
        
        return RedirectResponse(url=payment_url, status_code=302)
            
    except Exception as e:
        logger.error(f"Failed to redirect to payment: {str(e)}")
        return {"status": "0", "message": f"Failed to redirect to payment: {str(e)}"}

@app.get("/test-payment-urls/{payment_id}", tags=["NOWPayments API"])
async def test_payment_urls(
    payment_id: str = Path(..., description="NOWPayments payment ID")
):
    """
    Test different NOWPayments payment URL formats
    """
    payment_urls = [
        f"https://nowpayments.io/payment?iid={payment_id}",
        f"https://app.nowpayments.io/payment?iid={payment_id}",
        f"https://ui.nowpayments.io/pay/?paymentId={payment_id}",
        f"https://pay.nowpayments.io/{payment_id}",
        f"https://nowpayments.io/payment/?iid={payment_id}",
        f"https://app.nowpayments.io/payment/?iid={payment_id}"
    ]
    
    return {
        "status": "1",
        "message": "Payment URL formats for testing",
        "payment_id": payment_id,
        "urls": payment_urls,
        "recommended": payment_urls[0]
    }

@app.get("/test-nowpayments-payment/{payment_id}", tags=["NOWPayments API"])
async def test_nowpayments_payment_url(
    payment_id: str = Path(..., description="NOWPayments payment ID")
):
    """
    Test getting payment URL directly from NOWPayments API
    """
    try:
        # Get payment details from NOWPayments API
        response = requests.get(
            f"{NOWPAYMENTS_BASE_URL}/payment/{payment_id}",
            headers=get_nowpayments_headers()
        )
        
        if response.status_code == 200:
            payment_data = response.json()
            return {
                "status": "1",
                "message": "Payment details retrieved from NOWPayments",
                "payment_id": payment_id,
                "payment_data": payment_data,
                "payment_url": payment_data.get("payment_url"),
                "has_payment_url": "payment_url" in payment_data
            }
        else:
            return {
                "status": "0",
                "message": f"Failed to get payment from NOWPayments API: {response.status_code}",
                "error": response.text
            }
    except Exception as e:
        return {
            "status": "0",
            "message": f"Error testing NOWPayments payment: {str(e)}"
        }

@app.post("/test-payment-creation", tags=["NOWPayments API"])
async def test_payment_creation():
    """
    Test endpoint to create a sample payment and verify the payment URL
    """
    try:
        # Test data
        test_amount = 10.0
        test_currency = "btc"
        test_order_id = f"TEST-{int(datetime.utcnow().timestamp())}"
        test_description = "Test payment for URL verification"
        
        logger.info(f"Creating test payment with amount: {test_amount}, currency: {test_currency}")
        
        # First, get available currencies to verify support
        try:
            available_currencies = get_available_currencies()
            supported_currencies = available_currencies.get("currencies", [])
            logger.info(f"Supported currencies: {supported_currencies}")
        except Exception as e:
            logger.warning(f"Could not get available currencies: {str(e)}")
            supported_currencies = []
        
        # Create payment with NOWPayments
        nowpayments_response = create_nowpayments_payment(
            amount=test_amount,
            currency=test_currency,
            order_id=test_order_id,
            order_description=test_description
        )
        
        # Extract payment URL
        payment_url = nowpayments_response.get("payment_url")
        payment_id = nowpayments_response.get("payment_id")
        
        # Test the payment URL by making a request to check if it's accessible
        url_test_result = "Not tested"
        try:
            if payment_url:
                # Make a HEAD request to check if the URL is accessible
                url_response = requests.head(payment_url, timeout=10, allow_redirects=True)
                url_test_result = f"URL accessible: {url_response.status_code}"
            else:
                url_test_result = "No payment URL found"
        except Exception as e:
            url_test_result = f"URL test failed: {str(e)}"
        
        # Get payment details from NOWPayments API
        payment_details = None
        if payment_id:
            try:
                payment_status_response = requests.get(
                    f"{NOWPAYMENTS_BASE_URL}/payment/{payment_id}",
                    headers=get_nowpayments_headers(),
                    timeout=10
                )
                if payment_status_response.status_code == 200:
                    payment_details = payment_status_response.json()
            except Exception as e:
                logger.warning(f"Could not get payment details: {str(e)}")
        
        return {
            "status": "1",
            "message": "Test payment created successfully",
            "test_data": {
                "amount": test_amount,
                "currency": test_currency,
                "order_id": test_order_id,
                "description": test_description
            },
            "supported_currencies": supported_currencies,
            "nowpayments_response": nowpayments_response,
            "payment_details": payment_details,
            "payment_url": payment_url,
            "payment_id": payment_id,
            "url_test_result": url_test_result,
            "redirect_url": f"/nowpayments/redirect-to-payment/{payment_id}" if payment_id else None
        }
        
    except Exception as e:
        logger.error(f"Test payment creation failed: {str(e)}")
        return {
            "status": "0", 
            "message": f"Test payment creation failed: {str(e)}",
            "error": str(e)
        }
    try:
        # Create a test payment
        test_payload = {
            "price_amount": 10.0,
            "price_currency": "usd",
            "pay_currency": "usdterc20",
            "ipn_callback_url": "https://aitechnotech.in/xnode/nowpayments-ipn",
            "order_id": f"TEST-{int(datetime.utcnow().timestamp())}",
            "order_description": "Test Payment for Debugging"
        }
        
        logger.info(f"Creating test payment with payload: {test_payload}")
        
        response = requests.post(
            f"{NOWPAYMENTS_BASE_URL}/payment",
            json=test_payload,
            headers=get_nowpayments_headers()
        )
        
        logger.info(f"Test payment creation response: {response.status_code} - {response.text}")
        
        if response.status_code in [200, 201]:
            payment_data = response.json()
            payment_id = payment_data.get("payment_id")
            
            if payment_id:
                # Immediately check the payment status
                status_response = requests.get(
                    f"{NOWPAYMENTS_BASE_URL}/payment/{payment_id}",
                    headers=get_nowpayments_headers()
                )
                
                status_data = status_response.json() if status_response.status_code == 200 else None
                
                return {
                    "status": "1",
                    "message": "Test payment created and status checked",
                    "result": {
                        "creation_response": payment_data,
                        "status_response": status_data,
                        "payment_url": f"https://nowpayments.io/payment?iid={payment_id}",
                        "test_urls": [
                            f"https://nowpayments.io/payment?iid={payment_id}",
                            f"https://app.nowpayments.io/payment?iid={payment_id}",
                            f"https://ui.nowpayments.io/pay/?paymentId={payment_id}",
                            f"https://pay.nowpayments.io/{payment_id}"
                        ]
                    }
                }
            else:
                return {
                    "status": "0",
                    "message": "Payment created but no payment_id returned",
                    "result": {"creation_response": payment_data}
                }
        else:
            return {
                "status": "0",
                "message": f"Failed to create test payment. Status: {response.status_code}",
                "result": {"error": response.text}
            }
    except Exception as e:
        return {
            "status": "0",
            "message": f"Error creating test payment: {str(e)}",
            "result": {"error": str(e)}
        }

# Add the missing create_payment function before the buy-node function
async def create_payment(payment_data: PaymentCreate, current_user: User, db: Session):
    """
    Create a payment for node purchase
    """
    try:
        # Mapping node_id to plan name and price (should match get_node_plans)
        node_plan_info = {
            1: {"name": "Basic Node", "price": 2, "price_display": "$2"},
            2: {"name": "Pro Node", "price": 4, "price_display": "$4"},
            3: {"name": "Flexi Plan", "price": 1, "price_display": "$1"}
        }
        
        plan_info = node_plan_info.get(payment_data.node_id, {"name": f"Node {payment_data.node_id}", "price_display": "N/A", "price": 0})
        
        # Generate unique order ID
        timestamp = int(datetime.utcnow().timestamp())
        random_num = random.randint(100000, 999999)
        order_id = f"XNODE-{current_user.id}-{timestamp}-{random_num}"
        
        # Create payment with NOWPayments
        nowpayments_response = create_nowpayments_payment(
            amount=plan_info["price"],
            currency="usd",
            order_id=order_id,
            order_description=f"Purchase {plan_info['name']} for user {current_user.email}"
        )
        
        # Validate NOWPayments response
        if not nowpayments_response.get("payment_id"):
            logger.error(f"NOWPayments response missing payment_id: {nowpayments_response}")
            return {"status": "0", "message": "Failed to create payment: Missing payment ID from NOWPayments"}
        
        # Store payment in database
        payment = Payment(
            user_id=current_user.id,
            node_id=payment_data.node_id,
            nowpayments_payment_id=nowpayments_response.get("payment_id"),
            order_id=order_id,
            amount=plan_info["price"],
            currency="USD",
            pay_currency=payment_data.pay_currency or "btc",
            payment_status=nowpayments_response.get("payment_status", "waiting"),
            payment_url=nowpayments_response.get("payment_url"),
            nowpayments_response=json.dumps(nowpayments_response)
        )
        
        # Set expiration time (1 hour from now)
        payment.expires_at = datetime.utcnow() + timedelta(hours=1)
        
        db.add(payment)
        db.commit()
        db.refresh(payment)
        
        # Log successful payment creation
        logger.info(f"Payment created successfully: {nowpayments_response.get('payment_id')} for user {current_user.id}")
        
        return {
            "status": "1",
            "message": "Payment created successfully",
            "result": {
                "payment_id": nowpayments_response.get("payment_id"),
                "payment_url": nowpayments_response.get("payment_url"),
                "expires_at": payment.expires_at.isoformat() if payment.expires_at else None
            }
        }
        
    except Exception as e:
        db.rollback()
        logger.error(f"Failed to create payment: {str(e)}")
        return {"status": "0", "message": f"Failed to create payment. Error: {str(e)}"}

@app.post("/buy-node", tags=["USER SECTION"])
async def buy_node(
    node_id: int = Form(...),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    DEPRECATED: Use /create-payment instead for new implementations
    This endpoint is kept for backward compatibility but now creates a payment first
    """
    # Mapping node_id to plan name and price (should match get_node_plans)
    node_plan_info = {
        1: {"name": "Basic Node", "price": 2, "price_display": "$2"},
        2: {"name": "Pro Node", "price": 4, "price_display": "$4"},
        3: {"name": "Flexi Plan", "price": 1, "price_display": "$1"}
    }
    try:
        user = current_user
        if not user.is_active or not user.is_email_verified:
            return {"status": "0", "message": "Account is not active or email is not verified. Please complete registration first."}
        
        # KYC Verification Check - Only allow purchase if KYC is approved
        if user.kyc_status != "approved":
            return {"status": "0", "message": "KYC verification is required to purchase nodes. Please complete your KYC verification first."}
        
        plan_info = node_plan_info.get(node_id, {"name": f"Node {node_id}", "price_display": "N/A", "price": 0})
        
        # Create payment first
        payment_data = PaymentCreate(node_id=node_id)
        payment_response = await create_payment(payment_data, current_user, db)
        
        if payment_response["status"] == "0":
            return payment_response
        
        return {
            "status": "1",
            "message": "Payment created. Please complete the payment to activate your node.",
            "result": {
                "id": str(user.id),
                "user_name": user.user_name,
                "email": user.email,
                "server_plan": plan_info["name"],
                "payment_id": payment_response["result"]["payment_id"],
                "payment_url": payment_response["result"]["payment_url"],
                "status": "pending_payment",
                "order_total": plan_info["price_display"],
                "expires_at": payment_response["result"]["expires_at"]
            }
        }
    except Exception as e:
        db.rollback()
        return {"status": "0", "message": f"Failed to buy node. Error: {str(e)}"}

@app.get("/payment-status/{payment_id}", tags=["PAYMENTS"])
async def get_payment_status(
    payment_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Get payment status for a specific payment
    """
    try:
        # Find payment in our database
        payment = db.query(Payment).filter(
            Payment.nowpayments_payment_id == payment_id,
            Payment.user_id == current_user.id
        ).first()
        
        if not payment:
            return {"status": "0", "message": "Payment not found"}
        
        # Get latest status from NOWPayments
        try:
            nowpayments_status = get_payment_status(payment_id)
            
            # Update our database with latest status
            if nowpayments_status.get("payment_status"):
                payment.payment_status = nowpayments_status["payment_status"].lower()
                payment.updated_at = datetime.utcnow()
                db.commit()
                
        except Exception as e:
            logger.error(f"Failed to get status from NOWPayments: {str(e)}")
            # Continue with database status if API call fails
        
        # Get node plan info
        node_plan_info = {
            1: {"name": "Basic Node", "price": 2},
            2: {"name": "Pro Node", "price": 4},
            3: {"name": "Flexi Plan", "price": 1}
        }
        plan_info = node_plan_info.get(payment.node_id, {"name": f"Node {payment.node_id}", "price": payment.amount})
        
        # Check if node was created (for confirmed payments)
        user_node = None
        if payment.payment_status in ["finished", "confirmed"]:
            user_node = db.query(UserNode).filter(
                UserNode.user_id == payment.user_id,
                UserNode.payment_id == payment.nowpayments_payment_id
            ).first()
        
        return {
            "status": "1",
            "message": "Payment status retrieved successfully",
            "result": {
                "payment_id": payment.nowpayments_payment_id,
                "order_id": payment.order_id,
                "amount": payment.amount,
                "currency": payment.currency,
                "payment_status": payment.payment_status,
                "payment_url": payment.payment_url,
                "invoice_url": payment.invoice_url,
                "created_at": payment.created_at.isoformat() if payment.created_at else None,
                "updated_at": payment.updated_at.isoformat() if payment.updated_at else None,
                "expires_at": payment.expires_at.isoformat() if payment.expires_at else None,
                "plan_name": plan_info["name"],
                "node_created": bool(user_node),
                "node_status": user_node.status if user_node else None
            }
        }
        
    except Exception as e:
        logger.error(f"Failed to get payment status: {str(e)}")
        return {"status": "0", "message": f"Failed to get payment status: {str(e)}"}

@app.get("/my-payments", tags=["PAYMENTS"])
async def get_my_payments(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Get all payments for the current user
    """
    try:
        payments = db.query(Payment).filter(
            Payment.user_id == current_user.id
        ).order_by(Payment.created_at.desc()).all()
        
        # Node plan mapping
        node_plan_info = {
            1: {"name": "Basic Node", "price": 2},
            2: {"name": "Pro Node", "price": 4},
            3: {"name": "Flexi Plan", "price": 1}
        }
        
        payment_list = []
        for payment in payments:
            plan_info = node_plan_info.get(payment.node_id, {"name": f"Node {payment.node_id}", "price": payment.amount})
            
            # Check if node was created
            user_node = db.query(UserNode).filter(
                UserNode.user_id == payment.user_id,
                UserNode.payment_id == payment.nowpayments_payment_id
            ).first()
            
            payment_list.append({
                "payment_id": payment.nowpayments_payment_id,
                "order_id": payment.order_id,
                "amount": payment.amount,
                "currency": payment.currency,
                "payment_status": payment.payment_status,
                "payment_url": payment.payment_url,
                "created_at": payment.created_at.strftime("%Y-%m-%d %H:%M:%S") if payment.created_at else None,
                "expires_at": payment.expires_at.strftime("%Y-%m-%d %H:%M:%S") if payment.expires_at else None,
                "plan_name": plan_info["name"],
                "node_created": bool(user_node),
                "node_status": user_node.status if user_node else None
            })
        
        return {
            "status": "1",
            "message": "Payments retrieved successfully",
            "result": {
                "total_payments": len(payment_list),
                "payments": payment_list
            }
        }
        
    except Exception as e:
        logger.error(f"Failed to get user payments: {str(e)}")
        return {"status": "0", "message": f"Failed to get payments: {str(e)}"}

@app.get("/currencies", tags=["PAYMENTS"])
async def get_supported_currencies():
    """
    Get list of supported cryptocurrencies from NOWPayments
    """
    try:
        currencies = get_available_currencies()
        
        # Popular cryptocurrencies for easy reference (verified working with NOWPayments)
        popular_currencies = [
            "usdterc20", "usdc", "cro", "xec", "befi",  # From your working list
            "btc", "eth", "ltc", "bch", "xrp", "doge",  # Standard cryptocurrencies
            "ada", "dot", "link", "uni", "matic", "avax", "sol", "atom"  # Additional popular ones
        ]
        
        return {
            "status": "1",
            "message": "Currencies retrieved successfully",
            "result": {
                "currencies": currencies.get("currencies", []),
                "popular_currencies": popular_currencies,
                "total_count": len(currencies.get("currencies", []))
            }
        }
    except Exception as e:
        logger.error(f"Failed to get currencies: {str(e)}")
        return {"status": "0", "message": f"Failed to get currencies: {str(e)}"}

@app.post("/nowpayments-test-payment", tags=["PAYMENTS"])
async def test_nowpayments_payment_creation():
    """
    Test NOWPayments payment creation with minimal data
    """
    try:
        # Test with minimal required fields
        test_payload = {
            "price_amount": 10.0,
            "price_currency": "usd",
            "pay_currency": "usdterc20",  # Use USDT TRC20 which supports USD conversion
            "order_id": f"TEST-{random.randint(100000, 999999)}",
            "order_description": "Test payment for API validation",
            "ipn_callback_url": "https://aitechnotech.in/xnode/nowpayments-ipn"
        }
        
        logger.info(f"Testing NOWPayments payment creation with payload: {test_payload}")
        
        response = requests.post(
            f"{NOWPAYMENTS_BASE_URL}/payment",
            json=test_payload,
            headers=get_nowpayments_headers()
        )
        
        logger.info(f"NOWPayments test response status: {response.status_code}")
        logger.info(f"NOWPayments test response: {response.text}")
        
        if response.status_code in [200, 201]:  # Both 200 and 201 are success codes
            return {
                "status": "1",
                "message": "NOWPayments payment creation test successful",
                "result": {
                    "test_payload": test_payload,
                    "response": response.json()
                }
            }
        else:
            return {
                "status": "0",
                "message": f"NOWPayments payment creation test failed: {response.status_code}",
                "result": {
                    "test_payload": test_payload,
                    "error": response.text,
                    "status_code": response.status_code
                }
            }
            
    except Exception as e:
        logger.error(f"NOWPayments payment creation test failed: {str(e)}")
        return {
            "status": "0",
            "message": f"NOWPayments payment creation test failed: {str(e)}",
            "result": {
                "error": str(e)
            }
        }

@app.get("/nowpayments-test", tags=["PAYMENTS"])
async def test_nowpayments_connection():
    """
    Test NOWPayments API connection and get available currencies
    """
    try:
        # Test API connection
        api_status = "Unknown"
        try:
            response = requests.get(
                f"{NOWPAYMENTS_BASE_URL}/status",
                headers=get_nowpayments_headers(),
                timeout=10
            )
            if response.status_code == 200:
                api_status = "Connected"
            else:
                api_status = f"Error: {response.status_code}"
        except Exception as e:
            api_status = f"Failed: {str(e)}"
        
        # Get available currencies
        currencies = None
        try:
            currencies = get_available_currencies()
        except Exception as e:
            currencies = {"error": str(e)}
        
        # Test payment creation with minimal data
        test_payment = None
        try:
            test_response = create_nowpayments_payment(
                amount=1.0,
                currency="btc",
                order_id=f"TEST-{int(datetime.utcnow().timestamp())}",
                order_description="API Test"
            )
            test_payment = test_response
        except Exception as e:
            test_payment = {"error": str(e)}
        
        return {
            "status": "1",
            "message": "NOWPayments API test completed",
            "api_status": api_status,
            "api_url": NOWPAYMENTS_BASE_URL,
            "api_key": f"{NOWPAYMENTS_API_KEY[:10]}...",
            "available_currencies": currencies,
            "test_payment": test_payment
        }
        
    except Exception as e:
        return {
            "status": "0",
            "message": f"NOWPayments API test failed: {str(e)}",
            "error": str(e)
        }
    """
    Test NOWPayments API connection and credentials
    """
    try:
        # Test API connection by getting currencies
        currencies = get_available_currencies()
        
        # Test payment creation with minimal data
        test_payload = {
            "price_amount": 10.0,
            "price_currency": "usd",
            "order_id": "TEST-ORDER-123",
            "order_description": "Test payment",
            "ipn_callback_url": "https://aitechnotech.in/xnode/nowpayments-ipn"
        }
        
        logger.info(f"Testing NOWPayments API with payload: {test_payload}")
        
        return {
            "status": "1",
            "message": "NOWPayments API connection successful",
            "result": {
                "api_key": NOWPAYMENTS_API_KEY[:8] + "..." + NOWPAYMENTS_API_KEY[-4:],  # Show partial key for security
                "public_key": NOWPAYMENTS_PUBLIC_KEY,
                "base_url": NOWPAYMENTS_BASE_URL,
                "ipn_secret_configured": bool(NOWPAYMENTS_IPN_SECRET),
                "available_currencies_count": len(currencies.get("currencies", [])),
                "sample_currencies": currencies.get("currencies", [])[:5],  # Show first 5 currencies
                "test_payload": test_payload,
                "headers": get_nowpayments_headers()
            }
        }
    except Exception as e:
        logger.error(f"NOWPayments API test failed: {str(e)}")
        return {
            "status": "0", 
            "message": f"NOWPayments API test failed: {str(e)}",
            "result": {
                "api_key": NOWPAYMENTS_API_KEY[:8] + "..." + NOWPAYMENTS_API_KEY[-4:],
                "public_key": NOWPAYMENTS_PUBLIC_KEY,
                "base_url": NOWPAYMENTS_BASE_URL,
                "ipn_secret_configured": bool(NOWPAYMENTS_IPN_SECRET),
                "error": str(e)
            }
        }

@app.post("/nowpayments-ipn", tags=["PAYMENTS"])
async def nowpayments_ipn(request: Request, db: Session = Depends(get_db)):
    """
    NOWPayments IPN (Instant Payment Notification) webhook endpoint.
    This endpoint receives payment status updates from NOWPayments.
    """
    try:
        # Get raw request body
        body = await request.body()
        body_str = body.decode('utf-8')
        
        # Get signature from headers
        signature = request.headers.get('x-nowpayments-sig')
        
        # Verify signature if IPN secret is configured
        if NOWPAYMENTS_IPN_SECRET:
            if not signature:
                logger.error("Missing signature in IPN request")
                return {"status": "error", "message": "Missing signature"}
            
            if not verify_ipn_signature(body_str, signature):
                logger.error("Invalid IPN signature")
                return {"status": "error", "message": "Invalid signature"}
        
        # Parse the payload
        try:
            payload = json.loads(body_str)
        except json.JSONDecodeError as e:
            logger.error(f"Failed to parse IPN payload: {str(e)}")
            return {"status": "error", "message": "Invalid JSON payload"}
        
        logger.info(f"Received NOWPayments IPN: {payload}")
        
        # Extract payment information
        payment_id = payload.get("payment_id")
        payment_status = payload.get("payment_status")
        order_id = payload.get("order_id")
        
        if not payment_id or not payment_status:
            logger.error("Missing payment_id or payment_status in IPN payload")
            return {"status": "error", "message": "Missing required fields"}
        
        # Find the payment in our database
        payment = db.query(Payment).filter(
            Payment.nowpayments_payment_id == payment_id
        ).first()
        
        if not payment:
            logger.error(f"Payment not found for payment_id: {payment_id}")
            return {"status": "error", "message": "Payment not found"}
        
        # Store the IPN callback data
        existing_callbacks = []
        if payment.ipn_callbacks:
            try:
                existing_callbacks = json.loads(payment.ipn_callbacks)
            except:
                existing_callbacks = []
        
        existing_callbacks.append({
            "timestamp": datetime.utcnow().isoformat(),
            "payload": payload
        })
        payment.ipn_callbacks = json.dumps(existing_callbacks)
        
        # Update payment status
        old_status = payment.payment_status
        payment.payment_status = payment_status.lower()
        payment.updated_at = datetime.utcnow()
        
        # If payment is confirmed/finished, create the user node as purchased (pending activation)
        if payment_status.lower() in ["finished", "confirmed"]:
            # Check if node already exists to avoid duplicates
            existing_node = db.query(UserNode).filter(
                UserNode.user_id == payment.user_id,
                UserNode.payment_id == payment.nowpayments_payment_id
            ).first()
            
            if not existing_node:
                # Create the user node with Pending status (admin will activate)
                user_node = UserNode(
                    user_id=payment.user_id,
                    node_id=payment.node_id,
                    payment_id=payment.nowpayments_payment_id,
                    status="Pending",
                    order_total=f"${payment.amount}",
                    purchased_at=datetime.utcnow(),
                    purchase_date=datetime.utcnow()
                )
                db.add(user_node)
                
                # Get user and plan info for notifications
                user = db.query(User).filter(User.id == payment.user_id).first()
                node_plan_info = {
                    1: {"name": "Basic Node"},
                    2: {"name": "Pro Node"},
                    3: {"name": "Flexi Plan"}
                }
                plan_info = node_plan_info.get(payment.node_id, {"name": f"Node {payment.node_id}"})
                
                # Create notification for admin
                create_notification(
                    db=db,
                    user_id=payment.user_id,
                    notification_type="node_purchase",
                    title="Node Purchase Confirmed",
                    message=f"User {user.user_name if user else 'Unknown'} ({user.email if user else 'Unknown'}) successfully purchased {plan_info['name']} for ${payment.amount}"
                )
                
                # Create notification for user
                create_notification(
                    db=db,
                    user_id=payment.user_id,
                    notification_type="payment_confirmed",
                    title="Payment Confirmed",
                    message=f"Your payment for {plan_info['name']} has been confirmed. Your node will be activated by an admin shortly."
                )
                
                logger.info(f"Created UserNode for payment {payment_id}")
        
        db.commit()
        
        logger.info(f"Payment {payment_id} status updated from {old_status} to {payment_status}")
        
        return {"status": "ok", "message": "IPN processed successfully"}
        
    except Exception as e:
        db.rollback()
        logger.error(f"Failed to process NOWPayments IPN: {str(e)}")
        return {"status": "error", "message": "Internal server error"}

@app.post("/idenfy-webhook", tags=["KYC"])
async def idenfy_webhook(request: Request, db: Session = Depends(get_db)):
    """
    Webhook endpoint for iDenfy to notify KYC status changes.
    Set this URL in your iDenfy dashboard as the webhook/callback URL.
    """
    try:
        payload = await request.json()
        logger.info(f"Received iDenfy webhook payload: {payload}")
        
        # Example payload: {"clientId": "123", "status": "approved"}
        client_id = payload.get("clientId")
        kyc_status = payload.get("status")  # e.g., "approved", "rejected"
        
        if not client_id or not kyc_status:
            logger.error("Missing clientId or status in webhook payload")
            return {"status": "0", "message": "Missing clientId or status in payload."}
        
        user = db.query(User).filter(User.id == int(client_id)).first()
        if not user:
            logger.error(f"User not found for clientId: {client_id}")
            return {"status": "0", "message": "User not found for clientId."}
        
        # Store the full webhook payload for auditing
        user.kyc_response = json.dumps(payload)
        
        # Handle iDenfy status variations
        old_status = user.kyc_status
        if kyc_status.upper() in ["APPROVED", "APPROVED (SUSPECTED)"]:
            user.kyc_status = "approved"
        elif kyc_status.upper() in ["REJECTED", "DENIED"]:
            user.kyc_status = "rejected"
        else:
            user.kyc_status = kyc_status.lower()
        
        # Commit the changes
        db.commit()
        
        logger.info(f"KYC status updated for user {user.id} ({user.email}): {old_status} -> {user.kyc_status}")
        logger.info(f"Webhook payload: {payload}")
        logger.info(f"User KYC status in database: {user.kyc_status}")
        
        # Create notification if KYC is approved
        if kyc_status.upper() in ["APPROVED", "APPROVED (SUSPECTED)"]:
            create_notification(
                db=db,
                user_id=user.id,
                notification_type="kyc_verified",
                title="KYC Verification Successful",
                message=f"User {user.first_name} {user.last_name} ({user.email}) has been verified successfully"
            )
            logger.info(f"KYC verification notification created for user {user.id}")
        
        return {"status": "1", "message": f"KYC status updated to {kyc_status} for user {client_id}."}
    except Exception as e:
        db.rollback()
        logger.error(f"Failed to process webhook: {str(e)}")
        return {"status": "0", "message": f"Failed to process webhook: {str(e)}"}

@app.get("/idenfy-webhook-test", tags=["KYC"])
async def idenfy_webhook_test():
    """
    Test endpoint to verify webhook URL is accessible.
    This can be used to test if the webhook URL is reachable.
    """
    return {
        "status": "1", 
        "message": "Webhook endpoint is accessible",
        "timestamp": datetime.utcnow().isoformat()
    }

@app.post("/kyc/generate-token", tags=["KYC"])
async def kyc_generate_token(
    client_id: str = Form(...),
    first_name: str = Form(...),
    last_name: str = Form(...),
    auto_redirect: bool = False,
    db: Session = Depends(get_db)
):
    try:
        # Check if user exists and if KYC is already approved
        user = db.query(User).filter(User.id == int(client_id)).first()
        if not user:
            return {"status": "0", "message": "User not found."}
        if user.kyc_status == "approved":
            return {
                "status": "0",
                "message": "User KYC has already been verified.",
                "kyc_status": user.kyc_status
            }
        # Generate token as before
        result = generate_idenfy_v2_token(client_id, first_name, last_name)
        auth_token = result.get("authToken")
        full_redirect_url = f"https://ui.idenfy.com/mobile?authToken={auth_token}"
        # Store the full response in the database for auditing
        user.kyc_response = json.dumps(result)
        db.commit()
        if auto_redirect:
            return RedirectResponse(url=full_redirect_url)
        return {
            "status": "1",
            "message": "Token generated successfully.",
            "authToken": auth_token,
            "clientId": client_id,
            "redirectUrl": full_redirect_url
        }
    except Exception as e:
        db.rollback()
        return {"status": "0", "message": f"Failed to generate token: {str(e)}"}


@app.get("/kyc/check-status", tags=["KYC"])
async def check_kyc_status(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Check the current KYC status for the authenticated user.
    This endpoint fetches the latest data from the database.
    """
    try:
        # Fetch the latest user data from database
        user = db.query(User).filter(User.id == current_user.id).first()
        if not user:
            return {"status": "0", "message": "User not found."}
        
        # Check KYC status
        is_kyc_verified = user.kyc_status == "approved"
        idenfy_status = None
        
        # Parse kyc_response if available
        if user.kyc_response:
            try:
                import json
                kyc_data = json.loads(user.kyc_response)
                idenfy_status = kyc_data.get("status")
                # Double-check with iDenfy status
                if idenfy_status and idenfy_status.lower() in ["approved", "approved (suspected)"]:
                    is_kyc_verified = True
            except Exception as e:
                logger.error(f"Failed to parse KYC response for user {user.id}: {str(e)}")
        
        return {
            "status": "1",
            "message": "KYC status retrieved successfully",
            "result": {
                "user_id": user.id,
                "email": user.email,
                "kyc_status": user.kyc_status,
                "is_kyc_verified": is_kyc_verified,
                "idenfy_status": idenfy_status,
                "has_kyc_response": bool(user.kyc_response)
            }
        }
    except Exception as e:
        logger.error(f"Error checking KYC status: {str(e)}")
        return {"status": "0", "message": f"Failed to check KYC status: {str(e)}"}

def verify_kyc_required(current_user: User) -> dict:
    """
    Helper function to verify if user has completed KYC verification
    Returns a dict with status and message if verification fails
    """
    if current_user.kyc_status != "approved":
        return {
            "status": "0", 
            "message": "KYC verification is required. Please complete your KYC verification first."
        }
    return {"status": "1", "message": "KYC verified"}

@app.get("/kyc/can-purchase", tags=["KYC"])
async def can_purchase_nodes(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Check if the current user can purchase nodes based on KYC status
    """
    try:
        kyc_check = verify_kyc_required(current_user)
        
        return {
            "status": "1",
            "message": "KYC purchase check completed",
            "result": {
                "can_purchase": kyc_check["status"] == "1",
                "kyc_status": current_user.kyc_status,
                "message": kyc_check["message"],
                "user_id": current_user.id,
                "email": current_user.email
            }
        }
    except Exception as e:
        logger.error(f"Error checking purchase eligibility: {str(e)}")
        return {"status": "0", "message": f"Failed to check purchase eligibility: {str(e)}"}



##########################################################
## DEMO CODE ##
############################################################
# Shared response for all routes
unauthorized_response = {"status": "0", "message": "User Not authorized"}

# Dummy verify_token dependency for demo purposes
from fastapi import Depends

def verify_token():
    # In production, implement actual token verification logic
    pass

    # ------------------- SERVER DETAILS API -------------------
from pydantic import BaseModel

class ServerDetailsCreate(BaseModel):
    user_id: int
    node_id: int | None = None
    server_id: str | None = None
    status: str | None = None
    location: str | None = None
    ip_address: str | None = None
    hardware_specs: str | None = None
    software_specs: str | None = None
    ownership: str | None = None

@app.get("/admin/server/details/{user_id}", tags=["Server"])
async def get_server_details_admin(
    user_id: int,
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db),
):
    try:
        # Only Super Admin can view
        if (current_admin.role or "").lower() != "super admin":
            raise HTTPException(status_code=403, detail="Only Super Admin can view server details")
        
        # Get server details
        details = db.query(ServerDetails).filter(ServerDetails.user_id == user_id).first()
        if not details:
            raise HTTPException(status_code=404, detail="Server details not found for this user")
        
        # Find the user's completed payment to determine the correct node_id
        payment = db.query(Payment).filter(
            Payment.user_id == user_id,
            Payment.payment_status.in_(["confirmed", "finished", "success"])
        ).order_by(Payment.created_at.desc()).first()
        
        # Determine the correct node_id based on payment
        correct_node_id = None
        if payment:
            correct_node_id = payment.node_id
            if correct_node_id is None:
                # Infer node_id from amount using helper function
                correct_node_id = get_node_id_from_amount(payment.amount)
        
        # Get node plan info
        node_plan_info = {
            1: {"name": "Basic Node", "price_display": "$2"},
            2: {"name": "Pro Node", "price_display": "$4"},
            3: {"name": "Flexi Plan", "price_display": "$1"}
        }
        
        plan_info = node_plan_info.get(correct_node_id, {"name": f"Node {correct_node_id}", "price_display": "N/A"})
        
        return {
            "status": "1",
            "result": {
                "user_id": details.user_id,
                "node_id": correct_node_id,  # Use the correct node_id based on purchase
                "node_name": plan_info["name"],
                "server_id": details.server_id,
                "status": details.status,
                "location": details.location,
                "ip_address": details.ip_address,
                "hardware_specs": details.hardware_specs,
                "software_specs": details.software_specs,
                "ownership": details.ownership,
                "created_at": details.created_at,
                "updated_at": details.updated_at,
                "payment_amount": payment.amount if payment else None,
                "payment_status": payment.payment_status if payment else None,
            },
        }
    except HTTPException:
        raise
    except Exception as e:
        return {"status": "0", "message": f"Failed to fetch server details: {str(e)}"}

@app.get("/admin/server/details/order/{order_id}", tags=["Server"])
async def get_server_details_by_order_admin(
    order_id: str,
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db),
):
    """Get server details and correct node_id for a specific order"""
    try:
        # Only Super Admin can view
        if (current_admin.role or "").lower() != "super admin":
            raise HTTPException(status_code=403, detail="Only Super Admin can view server details")
        
        # Find the payment for this order
        payment = db.query(Payment).filter(Payment.order_id == order_id).first()
        if not payment:
            raise HTTPException(status_code=404, detail=f"Payment not found for order {order_id}")
        
        # Determine the correct node_id
        node_id = payment.node_id
        if node_id is None:
            # Infer node_id from amount using helper function
            node_id = get_node_id_from_amount(payment.amount)
        
        # Get existing server details if any
        details = db.query(ServerDetails).filter(ServerDetails.user_id == payment.user_id).first()
        
        # Get node plan info
        node_plan_info = {
            1: {"name": "Basic Node", "price_display": "$2"},
            2: {"name": "Pro Node", "price_display": "$4"},
            3: {"name": "Flexi Plan", "price_display": "$1"}
        }
        
        plan_info = node_plan_info.get(node_id, {"name": f"Node {node_id}", "price_display": f"${payment.amount}"})
        
        return {
            "status": "1",
            "result": {
                "user_id": payment.user_id,
                "order_id": payment.order_id,
                "node_id": node_id,
                "node_name": plan_info["name"],
                "amount": payment.amount,
                "payment_status": payment.payment_status,
                "server_id": details.server_id if details else None,
                "status": details.status if details else "Pending",
                "location": details.location if details else None,
                "ip_address": details.ip_address if details else None,
                "hardware_specs": details.hardware_specs if details else None,
                "software_specs": details.software_specs if details else None,
                "ownership": details.ownership if details else "Rented",
                "created_at": details.created_at if details else None,
                "updated_at": details.updated_at if details else None,
            },
        }
    except HTTPException:
        raise
    except Exception as e:
        return {"status": "0", "message": f"Failed to fetch server details: {str(e)}"}

@app.post("/admin/server/details", tags=["Server"])
async def create_or_update_server_details_admin(
    data: ServerDetailsCreate,
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db),
):
    try:
        # Only Super Admin can add/update
        if (current_admin.role or "").lower() != "super admin":
            raise HTTPException(status_code=403, detail="Only Super Admin can modify server details")

        # Ensure target user exists
        target_user = db.query(User).filter(User.id == data.user_id).first()
        if not target_user:
            raise HTTPException(status_code=404, detail="Target user not found")

        # STRICT PAYMENT STATUS CHECK: Only allow server assignment for completed payments
        # Find the user's payment(s)
        payments = db.query(Payment).filter(Payment.user_id == data.user_id).all()
        
        if not payments:
            return {
                "status": "0", 
                "message": f"No payment found for user {data.user_id}. Please ensure the user has made a payment."
            }
        
        # Check if any payment is completed
        completed_payment = None
        pending_payment = None
        
        for payment in payments:
            if payment.payment_status in ["confirmed", "finished", "success", "completed"]:
                completed_payment = payment
                break
            elif payment.payment_status in ["waiting", "pending", "processing"]:
                pending_payment = payment
        
        # Only allow server assignment for completed payments
        if not completed_payment:
            if pending_payment:
                return {
                    "status": "0", 
                    "message": f"Payment is not completed yet. Current payment status: '{pending_payment.payment_status}'. Please wait for payment confirmation before assigning server details. Order ID: {pending_payment.order_id}"
                }
            else:
                return {
                    "status": "0", 
                    "message": f"No completed payment found for user {data.user_id}. Payment statuses: {[p.payment_status for p in payments]}. Please ensure payment is completed before assigning server details."
                }
        
        # Use the completed payment
        payment = completed_payment
        
        # Validate node_id if provided
        if data.node_id is not None:
            expected_node_id = get_node_id_from_amount(payment.amount)
            
            if data.node_id != expected_node_id:
                return {
                    "status": "0",
                    "message": f"Node ID mismatch. User paid ${payment.amount} which corresponds to Node ID {expected_node_id}, but you're trying to assign Node ID {data.node_id}. Please assign the correct node based on the user's purchase."
                }
        
        # Ensure payment.node_id is set correctly
        expected_node_id = get_node_id_from_amount(payment.amount)
        if payment.node_id != expected_node_id:
            payment.node_id = expected_node_id
            logger.info(f"Updated payment.node_id for order {payment.order_id}: {payment.node_id} -> {expected_node_id}")
        
        # Log successful payment validation
        logger.info(f"Payment validation successful for user {data.user_id}, order {payment.order_id}, status: {payment.payment_status}, amount: ${payment.amount}")

        details = db.query(ServerDetails).filter(ServerDetails.user_id == data.user_id).first()
        if details:
            # Update existing
            details.node_id = data.node_id if data.node_id is not None else details.node_id
            details.server_id = data.server_id or details.server_id
            details.status = data.status or details.status
            details.location = data.location or details.location
            details.ip_address = data.ip_address or details.ip_address
            details.hardware_specs = data.hardware_specs or details.hardware_specs
            details.software_specs = data.software_specs or details.software_specs
            details.ownership = data.ownership or details.ownership
        else:
            details = ServerDetails(
                user_id=data.user_id,
                node_id=data.node_id,
                server_id=data.server_id,
                status=data.status,
                location=data.location,
                ip_address=data.ip_address,
                hardware_specs=data.hardware_specs,
                software_specs=data.software_specs,
                ownership=data.ownership,
            )
            db.add(details)
        db.commit()
        db.refresh(details)
        
        # Update UserNode status based on admin server details assignment
        # When server details are assigned, automatically activate the node
        payment = None
        
        # First, try to find payment with exact node_id match
        if data.node_id is not None:
            payment = db.query(Payment).filter(
                Payment.user_id == data.user_id,
                Payment.node_id == data.node_id
            ).first()
        
        # If no payment found with exact node_id, find any completed payment for this user
        if not payment:
            payment = db.query(Payment).filter(
                Payment.user_id == data.user_id,
                Payment.payment_status.in_(["confirmed", "finished", "success"])
            ).order_by(Payment.created_at.desc()).first()
        
        if payment:
            # Find the specific UserNode for this payment
            user_node = db.query(UserNode).filter(
                (UserNode.payment_id == payment.nowpayments_payment_id) |
                (UserNode.payment_id == payment.order_id)
            ).first()
            
            if user_node:
                old_status = user_node.status
                
                # When server details are assigned, automatically set status to Active
                # unless explicitly set to something else
                if data.status and data.status.lower() not in ["inactive", "stopped", "suspended", "failed", "error", "cancelled"]:
                    user_node.status = "Active"
                elif data.status:
                    # Map server status to UserNode status
                    if data.status.lower() in ["active", "running", "online", "provisioned"]:
                        user_node.status = "Active"
                    elif data.status.lower() in ["pending", "waiting", "processing"]:
                        user_node.status = "Pending"
                    elif data.status.lower() in ["inactive", "stopped", "suspended"]:
                        user_node.status = "Inactive"
                    elif data.status.lower() in ["failed", "error", "cancelled"]:
                        user_node.status = "Failed"
                    else:
                        user_node.status = data.status.title()
                else:
                    # If no status provided, default to Active when server details are assigned
                    user_node.status = "Active"
                
                # Log the status change
                logger.info(f"Updated UserNode status for user {data.user_id}, node {user_node.node_id}, order {payment.order_id}: {old_status} -> {user_node.status}")
                
                # Create notification if status changed to Active
                if user_node.status == "Active" and old_status != "Active":
                    create_notification(
                        db=db,
                        user_id=data.user_id,
                        notification_type="node_activated",
                        title="Node Activated",
                        message=f"Your node (Order: {payment.order_id}) has been successfully activated by admin!"
                    )
                elif user_node.status == "Inactive" and old_status == "Active":
                    create_notification(
                        db=db,
                        user_id=data.user_id,
                        notification_type="node_deactivated",
                        title="Node Deactivated",
                        message=f"Your node (Order: {payment.order_id}) has been deactivated by admin."
                    )
            else:
                # If no UserNode exists, create one with Active status
                user_node = UserNode(
                    user_id=data.user_id,
                    node_id=data.node_id or get_node_id_from_amount(payment.amount),
                    payment_id=payment.nowpayments_payment_id or payment.order_id,
                    status="Active",
                    order_total=f"${payment.amount}",
                    purchase_date=payment.created_at
                )
                db.add(user_node)
                logger.info(f"Created new UserNode with Active status for user {data.user_id}, order {payment.order_id}")
                
                # Create notification for new active node
                create_notification(
                    db=db,
                    user_id=data.user_id,
                    notification_type="node_activated",
                    title="Node Activated",
                    message=f"Your node (Order: {payment.order_id}) has been successfully activated by admin!"
                )
        else:
            logger.warning(f"No payment found for user {data.user_id}")
        
        db.commit()
        
        # Check if payment is actually completed before returning success
        if payment and payment.payment_status not in ["confirmed", "finished", "success", "completed"]:
            return {
                "status": "0",
                "message": f"? PAYMENT NOT VERIFIED - Current status: '{payment.payment_status}'. Please complete the payment before assigning server details.",
                "payment_status": payment.payment_status,
                "order_id": payment.order_id
            }
        
        # Only return success if payment is completed and node is active
        if user_node and user_node.status == "Active":
            return {
                "status": "1",
                "message": "Server details saved and node activated successfully!",
                "id": details.id,
                "node_status": user_node.status,
                "order_id": payment.order_id if payment else None
            }
        else:
            return {
                "status": "0",
                "message": "? NODE ACTIVATION FAILED - Server details saved but node could not be activated. Please check payment status.",
                "id": details.id,
                "node_status": user_node.status if user_node else "Unknown",
                "order_id": payment.order_id if payment else None
            }
    except HTTPException:
        raise
    except Exception as e:
        db.rollback()
        return {"status": "0", "message": f"Failed to save server details: {str(e)}"}



@app.get("/admin/debug/user-nodes/{user_id}", tags=["Admin"])
async def debug_user_nodes(
    user_id: int,
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    """
    Debug endpoint to check UserNode records for a specific user
    """
    try:
        # Only Super Admin can access debug info
        if (current_admin.role or "").lower() != "super admin":
            raise HTTPException(status_code=403, detail="Only Super Admin can access debug info")
        
        # Get all payments for this user
        payments = db.query(Payment).filter(Payment.user_id == user_id).all()
        
        # Get all UserNode records for this user
        user_nodes = db.query(UserNode).filter(UserNode.user_id == user_id).all()
        
        # Get server details for this user
        server_details = db.query(ServerDetails).filter(ServerDetails.user_id == user_id).first()
        
        payment_info = []
        for payment in payments:
            payment_info.append({
                "order_id": payment.order_id,
                "payment_id": payment.nowpayments_payment_id,
                "amount": payment.amount,
                "payment_status": payment.payment_status,
                "node_id": payment.node_id,
                "inferred_node_id": get_node_id_from_amount(payment.amount),
                "created_at": payment.created_at.isoformat() if payment.created_at else None
            })
        
        user_node_info = []
        for node in user_nodes:
            user_node_info.append({
                "id": node.id,
                "node_id": node.node_id,
                "payment_id": node.payment_id,
                "status": node.status,
                "order_total": node.order_total,
                "purchased_at": node.purchased_at.isoformat() if node.purchased_at else None
            })
        
        return {
            "status": "1",
            "user_id": user_id,
            "payments": payment_info,
            "user_nodes": user_node_info,
            "server_details": {
                "id": server_details.id if server_details else None,
                "node_id": server_details.node_id if server_details else None,
                "status": server_details.status if server_details else None,
                "server_id": server_details.server_id if server_details else None
            } if server_details else None
        }
        
    except Exception as e:
        logger.error(f"Debug endpoint error: {str(e)}")
        return {"status": "0", "message": f"Debug failed: {str(e)}"}



@app.post("/admin/refresh-node-status/{order_id}", tags=["Admin"])
async def refresh_node_status(
    order_id: str,
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    """
    Refresh and return the current node status for a specific order
    This helps debug status issues
    """
    try:
        # Only Super Admin can access
        if (current_admin.role or "").lower() != "super admin":
            raise HTTPException(status_code=403, detail="Only Super Admin can access this endpoint")
        
        # Find the payment for this order
        payment = db.query(Payment).filter(Payment.order_id == order_id).first()
        if not payment:
            return {"status": "0", "message": f"Payment not found for order {order_id}"}
        
        # Determine the correct node_id
        node_id = payment.node_id
        if node_id is None:
            node_id = get_node_id_from_amount(payment.amount)
        
        # Find UserNode by multiple methods
        user_node = None
        
        # Method 1: Find by payment_id
        if payment.nowpayments_payment_id:
            user_node = db.query(UserNode).filter(
                UserNode.payment_id == payment.nowpayments_payment_id
            ).first()
        
        # Method 2: Find by order_id
        if not user_node:
            user_node = db.query(UserNode).filter(
                UserNode.payment_id == payment.order_id
            ).first()
        
        # Method 3: Find by user_id and node_id
        if not user_node:
            user_node = db.query(UserNode).filter(
                UserNode.user_id == payment.user_id,
                UserNode.node_id == node_id
            ).first()
        
        # Method 4: Find any UserNode for this user
        if not user_node:
            user_node = db.query(UserNode).filter(
                UserNode.user_id == payment.user_id
            ).first()
        
        # Get server details
        server_details = db.query(ServerDetails).filter(ServerDetails.user_id == payment.user_id).first()
        
        return {
            "status": "1",
            "order_id": order_id,
            "payment": {
                "user_id": payment.user_id,
                "amount": payment.amount,
                "payment_status": payment.payment_status,
                "node_id": payment.node_id,
                "inferred_node_id": node_id,
                "nowpayments_payment_id": payment.nowpayments_payment_id
            },
            "user_node": {
                "id": user_node.id if user_node else None,
                "node_id": user_node.node_id if user_node else None,
                "payment_id": user_node.payment_id if user_node else None,
                "status": user_node.status if user_node else None,
                "order_total": user_node.order_total if user_node else None
            } if user_node else None,
            "server_details": {
                "id": server_details.id if server_details else None,
                "node_id": server_details.node_id if server_details else None,
                "status": server_details.status if server_details else None,
                "server_id": server_details.server_id if server_details else None
            } if server_details else None,
            "lookup_methods_tried": [
                "payment_id (nowpayments_payment_id)",
                "order_id", 
                "user_id + node_id",
                "any user_id"
            ]
        }
        
    except Exception as e:
        logger.error(f"Refresh node status error: {str(e)}")
        return {"status": "0", "message": f"Refresh failed: {str(e)}"}

@app.post("/admin/cleanup-duplicate-nodes/{user_id}", tags=["Admin"])
async def cleanup_duplicate_nodes(
    user_id: int,
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    """
    Clean up duplicate or conflicting UserNode records for a user
    This helps resolve status issues
    """
    try:
        # Only Super Admin can access
        if (current_admin.role or "").lower() != "super admin":
            raise HTTPException(status_code=403, detail="Only Super Admin can access this endpoint")
        
        # Get all UserNode records for this user
        user_nodes = db.query(UserNode).filter(UserNode.user_id == user_id).all()
        
        if not user_nodes:
            return {"status": "1", "message": "No UserNode records found for this user"}
        
        # Get all payments for this user
        payments = db.query(Payment).filter(Payment.user_id == user_id).all()
        
        if not payments:
            return {"status": "0", "message": "No payments found for this user"}
        
        # Find the most recent completed payment
        completed_payment = None
        for payment in payments:
            if payment.payment_status in ["confirmed", "finished", "success"]:
                if not completed_payment or payment.created_at > completed_payment.created_at:
                    completed_payment = payment
        
        if not completed_payment:
            return {"status": "0", "message": "No completed payment found for this user"}
        
        # Determine the correct node_id
        correct_node_id = get_node_id_from_amount(completed_payment.amount)
        correct_payment_id = completed_payment.nowpayments_payment_id or completed_payment.order_id
        
        # Find the correct UserNode record
        correct_user_node = None
        for node in user_nodes:
            if (node.payment_id == completed_payment.nowpayments_payment_id or 
                node.payment_id == completed_payment.order_id or
                node.payment_id == correct_payment_id):
                correct_user_node = node
                break
        
        # If no correct UserNode found, create one
        if not correct_user_node:
            correct_user_node = UserNode(
                user_id=user_id,
                node_id=correct_node_id,
                payment_id=correct_payment_id,
                status="Active",
                order_total=f"${completed_payment.amount}",
                purchase_date=completed_payment.created_at
            )
            db.add(correct_user_node)
            logger.info(f"Created correct UserNode for user {user_id}, order {completed_payment.order_id}")
        
        # Update the correct UserNode
        correct_user_node.status = "Active"
        correct_user_node.node_id = correct_node_id
        correct_user_node.payment_id = correct_payment_id
        
        # Delete duplicate/conflicting UserNode records
        deleted_count = 0
        for node in user_nodes:
            if node.id != correct_user_node.id:
                db.delete(node)
                deleted_count += 1
        
        # Update payment.node_id if needed
        if completed_payment.node_id != correct_node_id:
            completed_payment.node_id = correct_node_id
        
        db.commit()
        
        return {
            "status": "1",
            "message": f"Cleanup completed. Kept 1 UserNode, deleted {deleted_count} duplicates.",
            "result": {
                "user_id": user_id,
                "kept_user_node": {
                    "id": correct_user_node.id,
                    "node_id": correct_user_node.node_id,
                    "payment_id": correct_user_node.payment_id,
                    "status": correct_user_node.status
                },
                "deleted_count": deleted_count,
                "order_id": completed_payment.order_id
            }
        }
        
    except Exception as e:
        db.rollback()
        logger.error(f"Cleanup duplicate nodes error: {str(e)}")
        return {"status": "0", "message": f"Cleanup failed: {str(e)}"}

@app.get("/admin/test-db-connection", tags=["Admin"])
async def test_db_connection(
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    """
    Test database connection and basic queries
    """
    try:
        # Only Super Admin can access
        if (current_admin.role or "").lower() != "super admin":
            raise HTTPException(status_code=403, detail="Only Super Admin can access this endpoint")
        
        # Test basic queries
        user_count = db.query(User).count()
        payment_count = db.query(Payment).count()
        user_node_count = db.query(UserNode).count()
        server_details_count = db.query(ServerDetails).count()
        
        # Test a sample payment
        sample_payment = db.query(Payment).first()
        sample_payment_info = None
        if sample_payment:
            sample_payment_info = {
                "order_id": sample_payment.order_id,
                "user_id": sample_payment.user_id,
                "amount": sample_payment.amount,
                "payment_status": sample_payment.payment_status,
                "node_id": sample_payment.node_id
            }
        
        return {
            "status": "1",
            "message": "Database connection test successful",
            "result": {
                "user_count": user_count,
                "payment_count": payment_count,
                "user_node_count": user_node_count,
                "server_details_count": server_details_count,
                "sample_payment": sample_payment_info
            }
        }
        
    except Exception as e:
        logger.error(f"Database test error: {str(e)}")
        return {"status": "0", "message": f"Database test failed: {str(e)}"}

@app.post("/admin/update-payment-status", tags=["Admin"])
async def update_payment_status(
    order_id: str = Form(...),
    new_status: str = Form(...),
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    """
    Update payment status for a specific order
    This allows admins to manage payment statuses
    """
    try:
        # Only Super Admin can update payment status
        if (current_admin.role or "").lower() != "super admin":
            raise HTTPException(status_code=403, detail="Only Super Admin can update payment status")
        
        # Validate status
        valid_statuses = ["waiting", "pending", "processing", "confirmed", "finished", "success", "completed", "failed", "cancelled", "expired"]
        if new_status.lower() not in valid_statuses:
            return {
                "status": "0",
                "message": f"Invalid status '{new_status}'. Valid statuses: {', '.join(valid_statuses)}"
            }
        
        # Find the payment
        payment = db.query(Payment).filter(Payment.order_id == order_id).first()
        if not payment:
            return {"status": "0", "message": f"Payment not found for order {order_id}"}
        
        old_status = payment.payment_status
        payment.payment_status = new_status.lower()
        
        # If status is being set to completed, ensure node_id is set
        if new_status.lower() in ["confirmed", "finished", "success", "completed"]:
            if payment.node_id is None:
                payment.node_id = get_node_id_from_amount(payment.amount)
                logger.info(f"Auto-set node_id for order {order_id}: {payment.node_id}")
        
        db.commit()
        
        # Create notification for user if status changed to completed
        if new_status.lower() in ["confirmed", "finished", "success", "completed"] and old_status not in ["confirmed", "finished", "success", "completed"]:
            create_notification(
                db=db,
                user_id=payment.user_id,
                notification_type="payment_completed",
                title="Payment Completed",
                message=f"Your payment for order {order_id} has been completed successfully!"
            )
        
        logger.info(f"Updated payment status for order {order_id}: {old_status} -> {new_status}")
        
        return {
            "status": "1",
            "message": f"Payment status updated successfully",
            "result": {
                "order_id": order_id,
                "old_status": old_status,
                "new_status": new_status,
                "user_id": payment.user_id,
                "amount": payment.amount
            }
        }
        
    except Exception as e:
        db.rollback()
        logger.error(f"Update payment status error: {str(e)}")
        return {"status": "0", "message": f"Failed to update payment status: {str(e)}"}

@app.post("/admin/bulk-update-payment-status", tags=["Admin"])
async def bulk_update_payment_status(
    order_ids: str = Form(..., description="Comma-separated list of order IDs"),
    new_status: str = Form(...),
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    """
    Bulk update payment status for multiple orders
    This allows admins to manage multiple payment statuses at once
    """
    try:
        # Only Super Admin can update payment status
        if (current_admin.role or "").lower() != "super admin":
            raise HTTPException(status_code=403, detail="Only Super Admin can update payment status")
        
        # Validate status
        valid_statuses = ["waiting", "pending", "processing", "confirmed", "finished", "success", "completed", "failed", "cancelled", "expired"]
        if new_status.lower() not in valid_statuses:
            return {
                "status": "0",
                "message": f"Invalid status '{new_status}'. Valid statuses: {', '.join(valid_statuses)}"
            }
        
        # Parse order IDs
        order_id_list = [oid.strip() for oid in order_ids.split(",") if oid.strip()]
        if not order_id_list:
            return {"status": "0", "message": "No valid order IDs provided"}
        
        # Find all payments
        payments = db.query(Payment).filter(Payment.order_id.in_(order_id_list)).all()
        if not payments:
            return {"status": "0", "message": "No payments found for the provided order IDs"}
        
        updated_count = 0
        failed_count = 0
        results = []
        
        for payment in payments:
            try:
                old_status = payment.payment_status
                payment.payment_status = new_status.lower()
                
                # If status is being set to completed, ensure node_id is set
                if new_status.lower() in ["confirmed", "finished", "success", "completed"]:
                    if payment.node_id is None:
                        payment.node_id = get_node_id_from_amount(payment.amount)
                
                updated_count += 1
                results.append({
                    "order_id": payment.order_id,
                    "old_status": old_status,
                    "new_status": new_status,
                    "user_id": payment.user_id,
                    "amount": payment.amount,
                    "status": "success"
                })
                
                # Create notification for user if status changed to completed
                if new_status.lower() in ["confirmed", "finished", "success", "completed"] and old_status not in ["confirmed", "finished", "success", "completed"]:
                    create_notification(
                        db=db,
                        user_id=payment.user_id,
                        notification_type="payment_completed",
                        title="Payment Completed",
                        message=f"Your payment for order {payment.order_id} has been completed successfully!"
                    )
                    
            except Exception as e:
                failed_count += 1
                results.append({
                    "order_id": payment.order_id,
                    "old_status": payment.payment_status,
                    "new_status": "failed",
                    "user_id": payment.user_id,
                    "amount": payment.amount,
                    "status": "failed",
                    "error": str(e)
                })
        
        db.commit()
        
        logger.info(f"Bulk updated payment status for {updated_count} orders to '{new_status}', {failed_count} failed")
        
        return {
            "status": "1",
            "message": f"Bulk update completed. {updated_count} updated, {failed_count} failed.",
            "result": {
                "total_orders": len(order_id_list),
                "updated_count": updated_count,
                "failed_count": failed_count,
                "new_status": new_status,
                "results": results
            }
        }
        
    except Exception as e:
        db.rollback()
        logger.error(f"Bulk update payment status error: {str(e)}")
        return {"status": "0", "message": f"Failed to bulk update payment status: {str(e)}"}

# ------------------- ADVANCED FUNCTIONS SECTION -------------------

@app.post("/profile_kyc", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def profile_kyc():
    return unauthorized_response

@app.post("/fetch_country_data", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def fetch_country_data():
    return unauthorized_response

@app.post("/choose_doc_type", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def choose_doc_type():
    return unauthorized_response

@app.post("/upload_doc", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def upload_doc():
    return unauthorized_response

@app.post("/verify_user_status", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def verify_user_status():
    return unauthorized_response

@app.get("/check_status", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def check_status():
    return unauthorized_response

@app.get("/session_expired", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def session_expired():
    return unauthorized_response

@app.post("/resend_verification_email", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def resend_verification_email():
    return unauthorized_response

@app.post("/start_kyc_session", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def start_kyc_session():
    return unauthorized_response

@app.post("/update_user_profile", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def update_user_profile():
    return unauthorized_response

@app.post("/submit_address_proof", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def submit_address_proof():
    return unauthorized_response

@app.post("/submit_identity_proof", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def submit_identity_proof():
    return unauthorized_response

@app.post("/validate_passport_number", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def validate_passport_number():
    return unauthorized_response

@app.post("/face_verification", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def face_verification():
    return unauthorized_response

@app.post("/upload_signature", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def upload_signature():
    return unauthorized_response

@app.post("/get_verification_logs", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def get_verification_logs():
    return unauthorized_response

@app.post("/kyc_retry", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def kyc_retry():
    return unauthorized_response

@app.post("/get_kyc_result", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def get_kyc_result():
    return unauthorized_response

@app.post("/download_user_docs", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def download_user_docs():
    return unauthorized_response

@app.post("/session_activity_log", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def session_activity_log():
    return unauthorized_response

@app.post("/terminate_kyc_session", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def terminate_kyc_session():
    return unauthorized_response

@app.post("/scan_qr_code", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def scan_qr_code():
    return unauthorized_response

@app.post("/get_doc_upload_status", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def get_doc_upload_status():
    return unauthorized_response

@app.post("/auto_fill_kyc_data", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def auto_fill_kyc_data():
    return unauthorized_response

@app.post("/get_country_config", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def get_country_config():
    return unauthorized_response

@app.post("/validate_email_domain", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def validate_email_domain():
    return unauthorized_response

@app.post("/fetch_supported_docs", tags=["ADVANCED FUNCTIONS SECTION"], dependencies=[Depends(verify_token)])
def fetch_supported_docs():
    return unauthorized_response


@app.post("/node/invest", tags=["NODE SYSTEM"], dependencies=[Depends(verify_token)])
def invest_node():
    return {
        "status": True,
        "message": "Investment successful",
        "result": {
            "usdtAmount": 100,
            "vnodeAmount": 50,
            "tier": 1,
            "hasLicense": True
        }
    }

@app.post("/admin/workload/submit", tags=["NODE SYSTEM"], dependencies=[Depends(verify_token)])
def submit_workload():
    return {
        "status": True,
        "message": "Workload submitted successfully",
        "result": {
            "month": 7,
            "hourss": 100,
            "uptime": 99,
            "submitted": True
        }
    }

@app.post("/admin/reward", tags=["NODE SYSTEM"], dependencies=[Depends(verify_token)])
def calculate_reward():
    return {
        "status": True,
        "message": "Reward calculated successfully",
        "result": {
            "month": 7,
            "usdtReward": 70,
            "vnodeReward": 30
        }
    }

@app.post("/node/reward/claim", tags=["NODE SYSTEM"], dependencies=[Depends(verify_token)])
def claim_reward():
    return {
        "status": True,
        "message": "Reward claimed successfully",
        "result": {
            "usdtClaimed": 70,
            "vnodeClaimed": 30
        }
    }

@app.get("/node/invest", tags=["NODE SYSTEM"], dependencies=[Depends(verify_token)])
def get_investment():
    return {
        "status": True,
        "message": "Investment fetched successfully",
        "result": {
            "usdtAmount": 100,
            "vnodeAmount": 50,
            "tier": 1,
            "hasLicense": True
        }
    }

@app.get("/node/reward", tags=["NODE SYSTEM"], dependencies=[Depends(verify_token)])
def get_reward():
    return {
        "status": True,
        "message": "Reward details fetched",
        "result": {
            "month": 7,
            "usdtReward": 70,
            "vnodeReward": 30,
            "claimed": False
        }
    }
@app.get("/privacy-policy", tags=["INFO"])
def get_privacy_policy():
    privacy_policy_text = (
        "This Privacy Policy describes Our policies and procedures on the collection, use and disclosure of Your information "
        "when You use the Service and tells You about Your privacy rights and how the law protects You.\n\n"
        "We use Your Personal data to provide and improve the Service. By using the Service, You agree to the collection and "
        "use of information in accordance with this Privacy Policy. This Privacy Policy has been created with the help of the PrivacyPolicies.com."
    )
    
    interpretation_text = (
        "The words of which the initial letter is capitalized have meanings defined under the following conditions. "
        "The following definitions shall have the same meaning regardless of whether they appear in singular or in plural.\n\n"
        "Lorem ipsum dolor sit amet consectetur. Proin urna lorem odio consectetur pharetra nulla id. Et vestibulum id in massa "
        "viverra lorem nec felis. Mauris urna enim vestibulum et in. Metus fermentum egestas nulla malesuada lectus pretium. "
        "Nibh pretium egestas nulla malesuada lectus pretium. Nibh pretium egestas nulla malesuada lectus pretium. "
        "Dui suspendisse nec ultrices orci ut eget ultrices et suspendisse tempor. Elementum habitasse nunc orci ut. "
        "Metus scelerisque posuere diam at varius euismod. Pellentesque orci vestibulum sed dignissim egestas."
    )
    
    return {
        "privacy_policy": privacy_policy_text,
        "interpretation": interpretation_text
    }
@app.get("/admin/orders", tags=["Admin"])
async def admin_get_orders(db: Session = Depends(get_db)):
    """
    Get all orders with real-time payment status from NowPayments.
    Returns: List of orders with fields: order_id, customer, service, price, payment_status, provisioning
    """
    orders = []
    try:
        # Fetch all payments (orders)
        payments = db.query(Payment).all()
        # Node plan info (should match your buy_node logic)
        node_plan_info = {
            1: {"name": "Basic Node", "price": 2, "price_display": "$2"},
            2: {"name": "Pro Node", "price": 4, "price_display": "$4"},
            3: {"name": "Flexi Plan", "price": 1, "price_display": "$1"},
        }
        for payment in payments:
            # Get user info
            user = db.query(User).filter(User.id == payment.user_id).first()
            customer = user.user_name or user.email if user else "Unknown"
            # Get node/plan info - handle null node_id by inferring from amount
            node_id = payment.node_id
            if node_id is None:
                # Infer node_id from amount using helper function
                node_id = get_node_id_from_amount(payment.amount)
            
            plan_info = node_plan_info.get(node_id, {"name": f"Node {node_id}", "price_display": str(payment.amount)})
            # Get real-time payment status from NowPayments
            payment_status = "Unknown"
            try:
                np_status = get_payment_status(payment.nowpayments_payment_id)
                payment_status = np_status.get("payment_status", payment.payment_status)
            except Exception:
                payment_status = payment.payment_status or "Unknown"
            # Get the actual node status from UserNode table
            # First try to find by payment_id (most reliable)
            user_node = db.query(UserNode).filter(
                UserNode.payment_id == payment.nowpayments_payment_id
            ).first()
            
            # If not found, try by order_id
            if not user_node:
                user_node = db.query(UserNode).filter(
                    UserNode.payment_id == payment.order_id
                ).first()
            
            # If still not found, try by user_id and node_id
            if not user_node:
                user_node = db.query(UserNode).filter(
                    UserNode.user_id == payment.user_id,
                    UserNode.node_id == node_id  # Use the inferred node_id
                ).first()
            
            # Determine provisioning status based on UserNode status or payment status
            provisioning = "--"
            if user_node:
                provisioning = user_node.status
                logger.info(f"Found UserNode for order {payment.order_id}: status={user_node.status}, node_id={user_node.node_id}, payment_id={user_node.payment_id}")
            else:
                # Fallback to payment status if no UserNode exists
                if payment_status.lower() == "confirmed":
                    provisioning = "Pending"  # Payment confirmed but node not yet assigned
                elif payment_status.lower() == "waiting":
                    provisioning = "Pending"
                elif payment_status.lower() == "failed":
                    provisioning = "Failed"
                elif payment_status.lower() == "partially_paid":
                    provisioning = "In Queue"
                logger.warning(f"No UserNode found for order {payment.order_id}, user_id={payment.user_id}, payment.node_id={payment.node_id}, inferred_node_id={node_id}")
            
            # Compose order row
            orders.append({
                "order_id": payment.order_id,
                "user_id": payment.user_id,
                "node_id": node_id,  # Use inferred node_id instead of payment.node_id
                "customer": customer,
                "service": plan_info["name"],
                "price": plan_info["price_display"],
                "payment_status": payment_status,
                "provisioning": provisioning
            })
        return {"status": "1", "orders": orders}
    except Exception as e:
        return {"status": "0", "message": f"Failed to fetch orders: {str(e)}"}


# --- STAFF/ADMIN MANAGEMENT ENDPOINTS (UPDATED) ---
from pydantic import BaseModel, EmailStr
from typing import Optional, List
class StaffAdminCreate(BaseModel):
    full_name: str
    email: EmailStr
    role: str
    status: str  # 'Active' or 'Disabled'
    # Password will be auto-generated and sent via email

class StaffAdminUpdate(BaseModel):
    id: int
    full_name: Optional[str] = None
    email: Optional[EmailStr] = None
    role: Optional[str] = None
    status: Optional[str] = None

class StaffAdminDelete(BaseModel):
    id: int

class StaffAdminResponse(BaseModel):
    id: int
    full_name: Optional[str]
    email: EmailStr
    role: Optional[str]
    status: str
    last_login: Optional[str]


# ----------------------
# API Endpoints
# ----------------------
@app.get("/admin/staff", response_model=dict, tags=["Admin"])
async def list_staff_admins(
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    admins = db.query(Admin).all()
    result = []
    for admin in admins:
        result.append({
            "id": admin.id,
            "full_name": admin.full_name,
            "email": admin.email,
            "role": admin.role,
            "status": "Active" if admin.is_active else "Disabled",
            "last_login": admin.last_login.strftime("%Y-%m-%d %H:%M") if admin.last_login else None
        })
    return {"status": "1", "staff": result}


@app.post("/admin/staff", tags=["Admin"])
async def create_staff_admin(
    data: StaffAdminCreate,
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    # Check for duplicate email
    if db.query(Admin).filter(Admin.email == data.email).first():
        raise HTTPException(status_code=400, detail="Email already exists.")

    # Generate a random password
    import secrets
    import string
    password = ''.join(secrets.choice(string.ascii_letters + string.digits) for _ in range(12))
    hashed_password = pwd_context.hash(password)

    admin = Admin(
        email=data.email,
        password=hashed_password,
        full_name=data.full_name,
        role=data.role,
        is_active=(data.status == "Active"),
        created_at=datetime.utcnow(),
        updated_at=datetime.utcnow()
    )

    db.add(admin)
    try:
        db.commit()
        db.refresh(admin)
        
        # Send email with credentials
        try:
            send_admin_credentials_email(data.email, password, data.full_name, data.role)
        except Exception as e:
            logger.error(f"Failed to send admin credentials email: {str(e)}")
            
    except Exception as e:
        db.rollback()
        raise HTTPException(status_code=500, detail=f"Database error: {str(e)}")

    return {"status": "1", "message": "Staff/Admin created successfully. Credentials sent to email."}


@app.put("/admin/staff", tags=["Admin"])
async def update_staff_admin(
    data: StaffAdminUpdate,
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    admin = db.query(Admin).filter(Admin.id == data.id).first()
    if not admin:
        raise HTTPException(status_code=404, detail="Staff/Admin not found.")

    # Update fields if provided
    if data.full_name:
        admin.full_name = data.full_name
    if data.email:
        if db.query(Admin).filter(Admin.email == data.email, Admin.id != data.id).first():
            raise HTTPException(status_code=400, detail="Email already exists.")
        admin.email = data.email
    if data.role:
        admin.role = data.role
    if data.status:
        admin.is_active = (data.status == "Active")

    admin.updated_at = datetime.utcnow()

    try:
        db.commit()
    except Exception as e:
        db.rollback()
        raise HTTPException(status_code=500, detail=f"Database error: {str(e)}")

    return {"status": "1", "message": "Staff/Admin updated successfully."}


@app.delete("/admin/staff", tags=["Admin"])
async def delete_staff_admin(
    data: StaffAdminDelete,
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    admin = db.query(Admin).filter(Admin.id == data.id).first()
    if not admin:
        raise HTTPException(status_code=404, detail="Staff/Admin not found.")

    db.delete(admin)
    try:
        db.commit()
    except Exception as e:
        db.rollback()
        raise HTTPException(status_code=500, detail=f"Database error: {str(e)}")

    return {"status": "1", "message": "Staff/Admin deleted successfully."}


@app.post("/admin/staff/reset-password", tags=["Admin"])
async def reset_staff_admin_password(
    admin_id: int = Form(...),
    current_admin: Admin = Depends(get_current_admin),
    db: Session = Depends(get_db)
):
    """Reset password for a staff/admin and send new credentials via email"""
    admin = db.query(Admin).filter(Admin.id == admin_id).first()
    if not admin:
        raise HTTPException(status_code=404, detail="Staff/Admin not found.")

    # Generate a new random password
    import secrets
    import string
    new_password = ''.join(secrets.choice(string.ascii_letters + string.digits) for _ in range(12))
    hashed_password = pwd_context.hash(new_password)

    admin.password = hashed_password
    admin.updated_at = datetime.utcnow()

    try:
        db.commit()

        # Send email with new credentials
        try:
            send_admin_credentials_email(
                admin.email, 
                new_password,
                admin.full_name or "Admin",
                admin.role or "Admin",
            )
        except Exception as e:
            logger.error(f"Failed to send admin password reset email: {str(e)}")

        # Successful response
        return {
            "status": "1",
            "message": "Password reset successfully. New credentials sent to email.",
        }

    except Exception as e:
        db.rollback()
        raise HTTPException(status_code=500, detail=f"Database error: {str(e)}")

